import { getDb } from '../../db/client';
import { AppError } from '../../shared/errors/app-error';
import { BusinessMembershipRepository } from '../../shared/repositories/business-membership.repository';
import { buildTallyBook } from './build-tally-book';
import type { TallyRange, TallyVoucherType } from './tally.types';
import { TallyExportRepository } from './tally-export.repository';
import { toTallyXml } from './tally-xml';

export type TallyExportPayload = {
  file_name: string;
  xml: string;
  ledgers: number;
  stock_items: number;
  vouchers: Partial<Record<TallyVoucherType, number>>;
  warnings: string[];
};

export class TallyExportService {
  async export(
    businessId: string,
    accountId: string,
    range: TallyRange,
  ): Promise<TallyExportPayload> {
    const db = getDb();
    if (!db) {
      throw new AppError(
        'DATABASE_NOT_CONFIGURED',
        'Database is not configured',
        503,
      );
    }
    const member = await new BusinessMembershipRepository(
      db,
    ).hasBusinessMembership(businessId, accountId);
    if (!member) {
      throw new AppError(
        'FORBIDDEN',
        'You do not have access to this business',
        403,
      );
    }

    const repository = new TallyExportRepository(db);
    const [name, snapshot] = await Promise.all([
      repository.getBusinessName(businessId),
      repository.getSnapshot(businessId),
    ]);
    const book = buildTallyBook(snapshot, range);

    const vouchers: TallyExportPayload['vouchers'] = {};
    for (const voucher of book.vouchers) {
      vouchers[voucher.type] = (vouchers[voucher.type] ?? 0) + 1;
    }
    const slug = name.replace(/[^\p{L}\p{N}]+/gu, '_').replace(/^_|_$/g, '');

    return {
      file_name: `Tally_${slug || 'Business'}_${range.from ?? 'start'}_to_${range.to ?? 'today'}.xml`,
      xml: toTallyXml(book),
      ledgers: book.ledgers.length,
      stock_items: book.stockItems.length,
      vouchers,
      warnings: book.warnings,
    };
  }
}
