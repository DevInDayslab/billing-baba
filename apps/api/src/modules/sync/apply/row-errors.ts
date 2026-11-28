import type { ApplyOutcome, RowMutationInput } from './sync-apply.types';

type PostgresError = { code?: string; constraint_name?: string };

/** Drizzle wraps driver errors, so walk the cause chain for the Postgres one. */
export function postgresError(error: unknown): PostgresError | null {
  let current: unknown = error;
  for (let depth = 0; depth < 5 && current; depth++) {
    const candidate = current as PostgresError & { cause?: unknown };
    if (typeof candidate.code === 'string' && candidate.code.length === 5) {
      return candidate;
    }
    current = candidate.cause;
  }
  return null;
}

const DUPLICATE_MESSAGES: Record<string, string> = {
  uq_parties_business_mobile_active:
    'Another party already uses this mobile number',
  uq_items_business_barcode_active: 'Another item already uses this barcode',
  uq_unit_definitions_business_name_active:
    'A unit with this name already exists',
  uq_unit_definitions_business_short_name_active:
    'A unit with this short name already exists',
  uq_expense_categories_business_name:
    'An expense category with this name already exists',
  uq_expense_items_business_name:
    'An expense item with this name already exists',
  uq_income_categories_business_name:
    'An income category with this name already exists',
  uq_income_items_business_name: 'An income item with this name already exists',
  uq_loan_accounts_business_name:
    'A loan account with this name already exists',
  uq_bank_accounts_one_cash_per_business: 'A cash account already exists',
  uq_bank_accounts_one_default_bank: 'A default bank account is already set',
};

/**
 * Turns a database failure into a per-mutation sync error.
 *
 * Never forwards driver messages: they contain SQL and other rows' values.
 */
export function rowWriteFailure(
  input: RowMutationInput,
  error: unknown,
): ApplyOutcome {
  const pg = postgresError(error);
  const fail = (code: string, message: string): ApplyOutcome => ({
    status: 'error',
    result: { mutation_id: input.mutationId, code, message },
  });

  // Another tenant's row already owns this primary key; the client re-keys.
  if (pg?.code === '23505' && pg.constraint_name?.endsWith('_pkey')) {
    return fail('ID_TAKEN', 'This record id is already in use');
  }
  if (pg?.code === '23505') {
    return fail(
      'DUPLICATE',
      DUPLICATE_MESSAGES[pg.constraint_name ?? ''] ??
        'A matching record already exists',
    );
  }
  if (pg?.code === '23503') {
    return fail(
      'MISSING_REFERENCE',
      'A record this change depends on has not synced yet',
    );
  }
  if (pg?.code?.startsWith('22') || pg?.code?.startsWith('23')) {
    return fail('VALIDATION_FAILED', 'The server rejected a field value');
  }

  console.error(
    `[sync] ${input.operation} ${input.entityType}/${input.entityId} failed`,
    error,
  );
  return fail('INTERNAL_ERROR', 'The server could not save this change');
}

const NUMBERED_DOCUMENTS = new Set(['sales_documents', 'purchase_documents']);

/**
 * Two offline devices can give different drafts the same number. Save the
 * draft without it; finalize assigns the next free number.
 */
export async function withDraftNumberFallback<T>(
  entityType: string,
  values: Record<string, unknown>,
  write: (values: Record<string, unknown>) => Promise<T>,
): Promise<T> {
  try {
    return await write(values);
  } catch (error) {
    const pg = postgresError(error);
    const numberTaken =
      NUMBERED_DOCUMENTS.has(entityType) &&
      pg?.code === '23505' &&
      pg.constraint_name?.endsWith('_documents_business_series_number');
    if (!numberTaken) throw error;
    return write({ ...values, documentNumber: null });
  }
}
