import { sql } from 'drizzle-orm';

/**
 * Hard-deletes an account and everything it owns, in the caller's transaction.
 *
 * The database has no ON DELETE CASCADE on most business-scoped tables, so the
 * deletion order is derived from the live foreign-key graph (pg_constraint)
 * instead of a hand-maintained table list that would rot as tables are added.
 *
 * Retained for tax/GST bookkeeping: `subscriptions`, `subscription_payments`
 * and `subscription_history` rows are detached (account_id and business_id set
 * to NULL) rather than deleted. See docs/account-deletion.md.
 */

type Tx = {
  execute: (query: ReturnType<typeof sql>) => PromiseLike<unknown>;
};

type FkEdge = {
  child: string;
  parent: string;
  childCols: string[];
  parentCols: string[];
  nullable: boolean;
  onDelete: string;
};

export type PurgedStorageObject = {
  bucket: string;
  storageKey: string;
};

const RETAINED_TABLES = [
  'subscriptions',
  'subscription_payments',
  'subscription_history',
] as const;

/** Children kept (FK nulled) when a whole business is deleted. */
const DETACH_WHEN_BUSINESS_DELETED = new Set(['accounts', 'refresh_tokens']);

const UUID_RE =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

function rowsOf<T>(result: unknown): T[] {
  return Array.from(result as ArrayLike<T>);
}

function uuidList(ids: string[]): string {
  for (const id of ids) {
    if (!UUID_RE.test(id)) {
      throw new Error('Invalid identifier supplied to account purge');
    }
  }
  return ids.map((id) => `'${id}'`).join(',');
}

async function loadForeignKeys(tx: Tx): Promise<FkEdge[]> {
  const result = await tx.execute(sql`
    select
      c.conrelid::regclass::text as child,
      c.confrelid::regclass::text as parent,
      string_agg(quote_ident(ca.attname), ',' order by k.ord) as child_cols,
      string_agg(quote_ident(pa.attname), ',' order by k.ord) as parent_cols,
      bool_and(not ca.attnotnull) as nullable,
      c.confdeltype::text as on_delete
    from pg_constraint c
    cross join lateral unnest(c.conkey, c.confkey)
      with ordinality as k(ckey, pkey, ord)
    join pg_attribute ca on ca.attrelid = c.conrelid and ca.attnum = k.ckey
    join pg_attribute pa on pa.attrelid = c.confrelid and pa.attnum = k.pkey
    where c.contype = 'f'
      and c.connamespace = 'public'::regnamespace
    group by c.oid, c.conrelid, c.confrelid, c.confdeltype
  `);
  return rowsOf<{
    child: string;
    parent: string;
    child_cols: string;
    parent_cols: string;
    nullable: boolean;
    on_delete: string;
  }>(result).map((row) => ({
    child: row.child,
    parent: row.parent,
    childCols: row.child_cols.split(','),
    parentCols: row.parent_cols.split(','),
    nullable: row.nullable,
    onDelete: row.on_delete,
  }));
}

/** Statements are collected and sent in one round trip (remote DB latency). */
type Plan = string[];

function run(plan: Plan, statement: string): void {
  plan.push(statement);
}

/**
 * Deletes rows of `table` matching `where` after first removing (or, in
 * `detach` mode, un-linking) every row that references them.
 *
 * - `delete` mode: all dependants belong to the doomed scope and are removed.
 * - `detach` mode: nullable references are set to NULL so other people's data
 *   that merely points at the doomed row survives.
 */
function planPurge(
  plan: Plan,
  edges: FkEdge[],
  table: string,
  where: string,
  mode: 'delete' | 'detach',
  path: string[],
): void {
  for (const edge of edges) {
    if (edge.parent !== table) {
      continue;
    }
    if (edge.onDelete === 'c') {
      continue;
    }

    const childCols = edge.childCols.join(', ');
    const parentCols = edge.parentCols.join(', ');
    const matching = `(${childCols}) in (select ${parentCols} from ${table} where ${where})`;
    const nulls = edge.childCols.map((col) => `${col} = null`).join(', ');

    if (edge.child === table) {
      if (edge.nullable) {
        run(plan, `update ${table} set ${nulls} where ${where}`);
      }
      continue;
    }

    if (path.includes(edge.child)) {
      if (!edge.nullable) {
        throw new Error(
          `Account purge hit a required foreign-key cycle: ${path.join(' > ')} > ${edge.child}`,
        );
      }
      run(plan, `update ${edge.child} set ${nulls} where ${matching}`);
      continue;
    }

    const detach =
      edge.nullable &&
      (mode === 'detach' || DETACH_WHEN_BUSINESS_DELETED.has(edge.child));
    if (detach) {
      run(plan, `update ${edge.child} set ${nulls} where ${matching}`);
      continue;
    }

    planPurge(plan, edges, edge.child, matching, mode, [...path, table]);
  }

  run(plan, `delete from ${table} where ${where}`);
}

type CompanyColumn = { table: string; column: string };

/**
 * Company columns that have no foreign key, so walking the key graph cannot
 * find their rows.
 */
async function loadUnlinkedCompanyColumns(tx: Tx): Promise<CompanyColumn[]> {
  const result = await tx.execute(sql`
    select
      a.attrelid::regclass::text as table_name,
      a.attname::text as column_name
    from pg_attribute a
    join pg_class t on t.oid = a.attrelid
    where t.relnamespace = 'public'::regnamespace
      and t.relkind in ('r', 'p')
      and a.attname in ('business_id', 'company_id')
      and not a.attisdropped
      and not exists (
        select 1 from pg_constraint c
        where c.contype = 'f'
          and c.conrelid = a.attrelid
          and a.attnum = any (c.conkey)
      )
  `);
  return rowsOf<{ table_name: string; column_name: string }>(result).map(
    (row) => ({ table: row.table_name, column: row.column_name }),
  );
}

/** Plans the removal of whole businesses; `ids` comes from [uuidList]. */
async function planBusinessPurge(
  tx: Tx,
  plan: Plan,
  edges: FkEdge[],
  ids: string,
): Promise<void> {
  const retained: readonly string[] = RETAINED_TABLES;

  // Detach records we must retain for tax purposes.
  for (const table of retained) {
    run(
      plan,
      `update ${table} set business_id = null where business_id in (${ids})`,
    );
  }

  for (const { table, column } of await loadUnlinkedCompanyColumns(tx)) {
    if (!retained.includes(table)) {
      planPurge(plan, edges, table, `${column} in (${ids})`, 'delete', []);
    }
  }

  planPurge(plan, edges, 'businesses', `id in (${ids})`, 'delete', []);
}

/** Uploaded objects registered in `media_assets` rows matching `where`. */
async function loadStoredObjects(
  tx: Tx,
  where: string,
): Promise<PurgedStorageObject[]> {
  const rows = rowsOf<{
    bucket: string;
    storage_key: string;
    staging_storage_key: string | null;
  }>(
    await tx.execute(
      sql.raw(`
        select bucket, storage_key, staging_storage_key from media_assets
        where ${where}
      `),
    ),
  );
  const objects: PurgedStorageObject[] = [];
  for (const row of rows) {
    objects.push({ bucket: row.bucket, storageKey: row.storage_key });
    if (row.staging_storage_key) {
      objects.push({ bucket: row.bucket, storageKey: row.staging_storage_key });
    }
  }
  return objects;
}

/**
 * Hard-deletes one business and everything in it, in the caller's transaction.
 * The accounts of its owner and members are kept.
 */
export async function purgeBusinessData(
  tx: Tx,
  businessId: string,
): Promise<PurgedStorageObject[]> {
  const business = uuidList([businessId]);
  const edges = await loadForeignKeys(tx);

  // Collect uploaded objects before their registry rows disappear.
  const objects = await loadStoredObjects(tx, `business_id in (${business})`);

  const plan: Plan = [];
  await planBusinessPurge(tx, plan, edges, business);
  await tx.execute(sql.raw(plan.join(';\n')));
  return objects;
}

export async function purgeAccountData(
  tx: Tx,
  accountId: string,
): Promise<PurgedStorageObject[]> {
  const account = uuidList([accountId]);
  const edges = await loadForeignKeys(tx);

  const ownedRows = rowsOf<{ business_id: string }>(
    await tx.execute(sql`
      select distinct business_id from users
      where account_id = ${accountId}::uuid and role = 'owner'
    `),
  );
  const ownedIds = ownedRows.map((row) => row.business_id);
  const owned = ownedIds.length > 0 ? uuidList(ownedIds) : null;

  // Collect uploaded objects before their registry rows disappear.
  const objects = await loadStoredObjects(
    tx,
    `(business_id is not null and business_id in (${owned ?? 'null'}))
      or (uploaded_by = ${account} and business_id is null)`,
  );

  const plan: Plan = [];

  // Remember the account's live sessions (and those its deletion request
  // signed out) so its other devices are told the
  // account was deleted (and wipe their local copy) instead of a generic
  // "session expired". Expired entries are dropped on the way.
  run(plan, `delete from deleted_account_sessions where expires_at < now()`);
  run(
    plan,
    `insert into deleted_account_sessions (token_hash, expires_at)
      select token_hash, expires_at from refresh_tokens
      where account_id = ${account} and expires_at > now()
        and (revoked_at is null
          -- signed out by the deletion request itself
          or revoked_at >= (select deletion_requested_at from accounts where id = ${account}))
      on conflict (token_hash) do nothing`,
  );

  run(
    plan,
    `update accounts set avatar_media_asset_id = null where id = ${account}`,
  );

  // Detach records we must retain for tax purposes.
  for (const table of RETAINED_TABLES) {
    run(
      plan,
      `update ${table} set account_id = null where account_id = ${account}`,
    );
  }

  if (owned) {
    await planBusinessPurge(tx, plan, edges, owned);
  }

  // Account-level uploads that were not tied to a business (e.g. avatar).
  planPurge(
    plan,
    edges,
    'media_assets',
    `uploaded_by = ${account} and business_id is null`,
    'delete',
    [],
  );

  // Memberships in businesses owned by someone else: leave those businesses.
  planPurge(plan, edges, 'users', `account_id = ${account}`, 'detach', []);
  planPurge(plan, edges, 'accounts', `id = ${account}`, 'detach', []);

  await tx.execute(sql.raw(plan.join(';\n')));
  return objects;
}
