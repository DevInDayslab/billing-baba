/**
 * Creates the first super admin from environment variables. Run once per
 * environment:
 *
 *   ADMIN_BOOTSTRAP_EMAIL=… ADMIN_BOOTSTRAP_PASSWORD=… bun run admin:bootstrap
 *
 * The password is read from the environment only: it is never printed, logged
 * or written to a file. The new admin must change it at first sign-in.
 */
import 'dotenv/config';
import { eq } from 'drizzle-orm';
import {
  checkPasswordStrength,
  hashPassword,
} from '../modules/admin/admin.security';
import { closeDatabase, getDb } from './client';
import { adminRoles, adminUsers } from './schema';

async function main() {
  const db = getDb();
  if (!db) throw new Error('DATABASE_URL is not set');

  const email = process.env.ADMIN_BOOTSTRAP_EMAIL?.trim().toLowerCase();
  const password = process.env.ADMIN_BOOTSTRAP_PASSWORD;
  const name = process.env.ADMIN_BOOTSTRAP_NAME?.trim() || 'Super Admin';
  if (!email || !/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) {
    throw new Error('ADMIN_BOOTSTRAP_EMAIL must be a valid email address');
  }
  if (!password) throw new Error('ADMIN_BOOTSTRAP_PASSWORD is not set');
  const issue = checkPasswordStrength(password);
  if (issue) throw new Error(`ADMIN_BOOTSTRAP_PASSWORD rejected: ${issue}`);

  const [role] = await db
    .select()
    .from(adminRoles)
    .where(eq(adminRoles.key, 'super_admin'))
    .limit(1);
  if (!role) {
    throw new Error('super_admin role missing: run `bun run db:migrate` first');
  }

  const [existing] = await db
    .select({ id: adminUsers.id })
    .from(adminUsers)
    .where(eq(adminUsers.email, email))
    .limit(1);
  if (existing) {
    console.log('An admin with that email already exists. Nothing changed.');
    return;
  }

  await db.insert(adminUsers).values({
    email,
    name,
    roleId: role.id,
    passwordHash: await hashPassword(password),
    mustChangePassword: true,
  });
  console.log(
    `Super admin created for ${email}. Sign in and change the password.`,
  );
}

main()
  .catch((error) => {
    console.error(
      'Bootstrap failed:',
      error instanceof Error ? error.message : error,
    );
    process.exitCode = 1;
  })
  .finally(async () => {
    await closeDatabase();
  });
