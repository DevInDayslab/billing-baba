import { and, eq } from 'drizzle-orm';
import { AuthRepository } from '../../modules/auth/auth.repository';
import { BusinessRepository } from '../../modules/business/business.repository';
import type { Database } from '../client';
import { godowns } from '../schema/inventory/tables';
import { seedSampleCatalog } from './demo-seeder';

export const SAMPLE_BUSINESS_NAME = 'Sample Business';

/** Creates a business owned by [account] and fills it with sample masters. */
export async function createSampleBusiness(
  db: Database,
  account: { id: string; phone: string },
): Promise<void> {
  const business = await new BusinessRepository(db).createWithBootstrap(
    account.id,
    {
      name: SAMPLE_BUSINESS_NAME,
      business_type: 'Retail',
      state: 'Maharashtra',
      state_code: '27',
      pincode: undefined,
      account_books_beginning_date: undefined,
      upi_id: undefined,
    },
    account.phone.slice(-10),
  );

  const memberships = await new AuthRepository(db).findMembershipsByAccountId(
    account.id,
  );
  const owner = memberships.find((row) => row.businessId === business.id);
  const [godown] = await db
    .select({ id: godowns.id })
    .from(godowns)
    .where(
      and(eq(godowns.businessId, business.id), eq(godowns.isDefault, true)),
    )
    .limit(1);
  if (!owner || !godown) {
    throw new Error('Sample business is missing its owner or default godown');
  }

  await seedSampleCatalog(
    { businessId: business.id, accountId: account.id, userId: owner.userId },
    godown.id,
  );
}
