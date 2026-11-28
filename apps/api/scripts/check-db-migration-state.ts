import 'dotenv/config';
import postgres from 'postgres';

const sql = postgres(process.env.DATABASE_URL!, { max: 1 });
const enums = await sql`
  SELECT enumlabel FROM pg_enum e
  JOIN pg_type t ON e.enumtypid = t.oid
  WHERE t.typname = 'subscription_plan'
`;
console.log(
  'enum values:',
  enums.map((r) => r.enumlabel),
);
const migrations = await sql`
  SELECT id, hash, created_at FROM drizzle.__drizzle_migrations
  ORDER BY created_at DESC LIMIT 8
`;
console.log('recent migrations:', migrations);
const cols = await sql`
  SELECT column_name FROM information_schema.columns
  WHERE table_name = 'subscriptions' AND column_name = 'account_id'
`;
console.log('subscriptions.account_id:', cols);
await sql.end();
