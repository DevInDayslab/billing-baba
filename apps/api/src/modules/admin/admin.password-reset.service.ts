import { createHash, randomBytes } from 'node:crypto';
import { sql } from 'drizzle-orm';
import type { AdminConfig } from '../../config/app_config';
import type { Database } from '../../db/client';
import { sendWithResend } from '../../providers/email/resend-email';
import { AppError } from '../../shared/errors/app-error';
import { AdminRepository } from './admin.repository';
import { checkPasswordStrength, hashPassword } from './admin.security';
import type { AdminActor } from './admin.types';

type Row = Record<string, unknown>;
const rows = <T extends Row>(result: unknown): T[] =>
  Array.from(result as ArrayLike<T>);

export const RESET_TTL_MINUTES = 30;
/** At most this many reset emails per admin per hour. */
const MAX_PER_HOUR = 3;

const hashToken = (token: string) =>
  createHash('sha256').update(token).digest('hex');

const INVALID_LINK = () =>
  new AppError(
    'RESET_LINK_INVALID',
    'This reset link is invalid or has expired. Ask for a new one.',
    400,
  );

function resetEmail(name: string, link: string) {
  const safeName = name.replace(/[<>&"]/g, '');
  return {
    subject: 'Reset your Billing Baba admin password',
    text: `Hi ${safeName},\n\nUse this link to set a new password for the Billing Baba admin panel. It works once and expires in ${RESET_TTL_MINUTES} minutes:\n\n${link}\n\nIf you did not ask for this, ignore this email; your password stays the same.`,
    html: `<p>Hi ${safeName},</p><p>Use the button below to set a new password for the Billing Baba admin panel. It works once and expires in ${RESET_TTL_MINUTES} minutes.</p><p><a href="${link}" style="display:inline-block;padding:10px 16px;background:#111;color:#fff;border-radius:8px;text-decoration:none">Set a new password</a></p><p style="color:#666;font-size:13px">If you did not ask for this, ignore this email; your password stays the same.</p>`,
  };
}

export class AdminPasswordResetService {
  constructor(
    private readonly db: Database,
    private readonly config: AdminConfig,
    private readonly send = sendWithResend,
  ) {}

  /**
   * Always resolves the same way whether or not the email exists, so the
   * endpoint cannot be used to discover admin accounts.
   */
  async request(email: string, actor: AdminActor): Promise<void> {
    const mail = this.config.email;
    if (!mail) {
      throw new AppError(
        'EMAIL_NOT_CONFIGURED',
        'Password reset by email is not set up on this server. Ask a super admin to reset your password.',
        503,
      );
    }
    const repo = new AdminRepository(this.db);
    const user = await repo.findUserByEmail(email);
    if (!user?.isActive) return;

    const [recent] = rows<Row>(
      await this.db.execute(sql`
        select count(*)::int as n from admin_password_resets
        where admin_user_id = ${user.id}::uuid and created_at > now() - interval '1 hour'`),
    );
    if (Number(recent?.n ?? 0) >= MAX_PER_HOUR) return;

    const token = randomBytes(32).toString('base64url');
    await this.db.transaction(async (tx) => {
      const t = tx as unknown as Database;
      // Only the newest link works.
      await t.execute(sql`
        update admin_password_resets set used_at = now()
        where admin_user_id = ${user.id}::uuid and used_at is null`);
      await t.execute(sql`
        insert into admin_password_resets (admin_user_id, token_hash, expires_at)
        values (${user.id}::uuid, ${hashToken(token)},
                now() + make_interval(mins => ${RESET_TTL_MINUTES}))`);
      await new AdminRepository(t).insertAudit(
        { ...actor, id: user.id, email: user.email },
        {
          action: 'auth.password_reset_requested',
          resourceType: 'admin_user',
          resourceId: user.id,
          summary: 'Asked for a password reset email',
        },
      );
    });

    const link = `${mail.panelUrl}/reset-password?token=${encodeURIComponent(token)}`;
    const sent = await this.send(mail.resendApiKey, mail.from, {
      to: user.email,
      ...resetEmail(user.name, link),
    });
    if (!sent.ok) {
      throw new AppError(
        'EMAIL_SEND_FAILED',
        'Could not send the reset email. Try again in a few minutes.',
        502,
      );
    }
  }

  async reset(token: string, password: string, actor: AdminActor) {
    const issue = checkPasswordStrength(password);
    if (issue) throw new AppError('WEAK_PASSWORD', issue, 400);
    const passwordHash = await hashPassword(password);

    await this.db.transaction(async (tx) => {
      const t = tx as unknown as Database;
      const [row] = rows<Row>(
        await t.execute(sql`
          update admin_password_resets set used_at = now()
          where token_hash = ${hashToken(token)} and used_at is null and expires_at > now()
          returning admin_user_id`),
      );
      if (!row) throw INVALID_LINK();
      const repo = new AdminRepository(t);
      const user = await repo.findUserById(String(row.admin_user_id));
      if (!user?.isActive) throw INVALID_LINK();
      await repo.updateUser(user.id, {
        passwordHash,
        mustChangePassword: false,
        failedLoginCount: 0,
        lockedUntil: null,
        // Signs out every existing session.
        tokenVersion: user.tokenVersion + 1,
      });
      await repo.insertAudit(
        { ...actor, id: user.id, email: user.email },
        {
          action: 'auth.password_reset',
          resourceType: 'admin_user',
          resourceId: user.id,
          summary: 'Set a new password from an email reset link',
        },
      );
    });
  }
}
