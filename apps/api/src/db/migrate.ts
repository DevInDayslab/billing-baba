import 'dotenv/config';
import { readMigrationFiles } from 'drizzle-orm/migrator';
import postgres from 'postgres';

const connectionString = process.env.DATABASE_URL;
if (!connectionString) {
  throw new Error('DATABASE_URL is not set');
}
const databaseUrl: string = connectionString;

const MIGRATIONS_FOLDER = './drizzle/migrations';
const MIGRATIONS_SCHEMA = 'drizzle';
const MIGRATIONS_TABLE = '__drizzle_migrations';

/**
 * Drizzle's default migrator runs all pending files in one transaction.
 * PostgreSQL requires new enum values to be committed before use (55P04).
 */
async function runMigrations() {
  console.log('Running migrations...');

  const sql = postgres(databaseUrl, { max: 1, prepare: false });

  try {
    await sql.unsafe(`CREATE SCHEMA IF NOT EXISTS "${MIGRATIONS_SCHEMA}"`);
    await sql.unsafe(`
      CREATE TABLE IF NOT EXISTS "${MIGRATIONS_SCHEMA}"."${MIGRATIONS_TABLE}" (
        id SERIAL PRIMARY KEY,
        hash text NOT NULL,
        created_at bigint
      )
    `);

    const migrations = readMigrationFiles({
      migrationsFolder: MIGRATIONS_FOLDER,
    });
    const [lastApplied] = await sql<{ created_at: string | number | null }[]>`
      SELECT created_at
      FROM drizzle.__drizzle_migrations
      ORDER BY created_at DESC
      LIMIT 1
    `;

    const lastMillis =
      lastApplied?.created_at != null ? Number(lastApplied.created_at) : 0;

    for (const migration of migrations) {
      if (migration.folderMillis <= lastMillis) {
        continue;
      }

      await sql.begin(async (tx) => {
        for (const statement of migration.sql) {
          const trimmed = statement.trim();
          if (trimmed.length === 0) {
            continue;
          }
          await tx.unsafe(trimmed);
        }
        await tx`
          INSERT INTO drizzle.__drizzle_migrations (hash, created_at)
          VALUES (${migration.hash}, ${migration.folderMillis})
        `;
      });

      console.log(`Applied migration (${migration.folderMillis})`);
    }

    console.log('Migrations complete');
  } finally {
    await sql.end();
  }
}

runMigrations().catch((error) => {
  console.error('Migration failed:', error);
  process.exit(1);
});
