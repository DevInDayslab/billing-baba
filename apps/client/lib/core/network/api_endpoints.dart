/// API endpoint path constants.
abstract final class ApiEndpoints {
  static const auth = '/api/v1/auth';
  static const businesses = '/api/v1/businesses';
  static String business(String id) => '$businesses/$id';
  static String businessCancelDeletion(String id) =>
      '${business(id)}/cancel-deletion';
  static const businessProfile = '/api/v1/business/profile';
  static const businessCommerceSettings = '/api/v1/business/commerce-settings';
  static const businessLogo = '/api/v1/business/logo';
  static const businessSignature = '/api/v1/business/signature';
  static const businessStamp = '/api/v1/business/stamp';
  static const businessUpiQr = '/api/v1/business/upi-qr';
  static const authAvatar = '/api/v1/auth/me/avatar';
  static const gstinVerify = '/api/v1/gstin/verify';
  static const parties = '/api/v1/parties';
  static String party(String id) => '/api/v1/parties/$id';
  static String partyDeleteStatus(String id) =>
      '/api/v1/parties/$id/delete-status';
  static String partyLedger(String id) => '/api/v1/parties/$id/ledger';
  static String partyNotes(String id) => '/api/v1/parties/$id/notes';
  static String partyLoyalty(String id) => '/api/v1/parties/$id/loyalty';
  static String partyProfileImage(String id) =>
      '/api/v1/parties/$id/profile-image';
  static String partyLoyaltyTransactions(String id) =>
      '/api/v1/parties/$id/loyalty/transactions';
  static const settings = '/api/v1/settings';
  static const loyaltyRules = '$settings/loyalty-rules';
  static const crmLeads = '/api/v1/crm/leads';
  static String crmLead(String id) => '/api/v1/crm/leads/$id';
  static String crmLeadActivities(String id) =>
      '/api/v1/crm/leads/$id/activities';
  static const crmContacts = '/api/v1/crm/contacts';
  static String crmContact(String id) => '/api/v1/crm/contacts/$id';
  static String crmContactActivities(String id) =>
      '/api/v1/crm/contacts/$id/activities';
  static const crmDeals = '/api/v1/crm/deals';
  static String crmDeal(String id) => '/api/v1/crm/deals/$id';
  static const todos = '/api/v1/todos';
  static String todo(String id) => '/api/v1/todos/$id';
  static const sync = '/api/v1/sync';
  static const syncDevices = '$sync/devices';
  static const syncStatus = '$sync/status';
  static const syncBootstrap = '$sync/bootstrap';
  static String syncBootstrapChunk(String bootstrapId, int chunkIndex) =>
      '$syncBootstrap/$bootstrapId/chunks/$chunkIndex';
  static const syncPush = '$sync/push';
  static const syncPull = '$sync/pull';
  static const syncMediaUploads = '$sync/media/uploads';
  static const syncMediaUploadsComplete = '$sync/media/uploads/complete';
  static String syncMediaUrl(String assetId) => '$sync/media/$assetId/url';
  static const health = '/api/v1/health';

  static const nazdikwalaIntegration = '/api/v1/integrations/nazdikwala';

  static const inventory = '/api/v1/inventory';
  static const inventoryCategories = '$inventory/categories';
  static String inventoryCategory(String id) => '$inventoryCategories/$id';

  static const inventoryBrands = '$inventory/brands';
  static String inventoryBrand(String id) => '$inventoryBrands/$id';

  static const inventoryUnits = '$inventory/units';
  static String inventoryUnit(String id) => '$inventoryUnits/$id';

  static const inventoryUnitConversions = '$inventory/unit-conversions';
  static String inventoryUnitConversion(String id) =>
      '$inventoryUnitConversions/$id';

  static const inventoryGodowns = '$inventory/godowns';
  static String inventoryGodown(String id) => '$inventoryGodowns/$id';

  static const inventoryItems = '$inventory/items';
  static const inventoryItemsAlternativesIndex =
      '$inventoryItems/alternatives-index';
  static String inventoryItem(String id) => '$inventoryItems/$id';
  static String inventoryItemSuppliers(String itemId) =>
      '${inventoryItem(itemId)}/suppliers';
  static String inventoryItemBom(String itemId) =>
      '${inventoryItem(itemId)}/bom';
  static String inventoryItemImages(String itemId) =>
      '${inventoryItem(itemId)}/images';
  static String inventoryItemImage(String itemId, String imageId) =>
      '${inventoryItemImages(itemId)}/$imageId';
  static String inventoryItemImagesReorder(String itemId) =>
      '${inventoryItemImages(itemId)}/reorder';
  static String inventoryItemLocationPhoto(String locationId) =>
      '${inventoryItemLocation(locationId)}/photo';

  static const documentAttachments = '/api/v1/document-attachments';
  static String documentAttachmentsFor(String entityType, String entityId) =>
      '$documentAttachments?entity_type=$entityType&entity_id=$entityId';
  static String documentAttachment(String id) => '$documentAttachments/$id';
  static String documentAttachmentDownloadUrl(String id) =>
      '$documentAttachments/$id/url';

  static const storageImages = '/api/v1/storage/images';
  static String storageImageVariants(String sourceAssetId) =>
      '$storageImages/$sourceAssetId/variants';
  static String storageImageVariantUrl(String sourceAssetId, String variant) =>
      '$storageImages/$sourceAssetId/variants/$variant/url';
  static String storageFileUrl(String assetId) =>
      '/api/v1/storage/files/$assetId/url';

  static String inventoryItemTierPrices(String itemId) =>
      '${inventoryItem(itemId)}/tier-prices';
  static String inventoryItemTierPrice(String itemId, String tier) =>
      '${inventoryItemTierPrices(itemId)}/$tier';
  static String inventoryItemPriceHistory(String itemId) =>
      '${inventoryItem(itemId)}/price-history';

  static String listAlternatives(String itemId) =>
      '/api/v1/inventory/items/$itemId/alternatives';
  static String addAlternative(String itemId) =>
      '/api/v1/inventory/items/$itemId/alternatives';
  static String removeAlternative(String itemId, String altId) =>
      '/api/v1/inventory/items/$itemId/alternatives/$altId';
  static String reorderAlternatives(String itemId) =>
      '/api/v1/inventory/items/$itemId/alternatives/reorder';
  static String itemRecommendations(String itemId) =>
      '/api/v1/inventory/items/$itemId/alternatives/recommendations';

  static const inventoryItemLocations = '$inventory/item-locations';
  static String inventoryItemLocation(String id) =>
      '$inventoryItemLocations/$id';
  static String inventoryItemLocationHistory(String id) =>
      '${inventoryItemLocation(id)}/history';

  static const inventoryStockLevels = '$inventory/stock-levels';
  static String inventoryStockLevel(String id) => '$inventoryStockLevels/$id';

  static const inventoryMovements = '$inventory/movements';
  static String inventoryMovement(String id) => '$inventoryMovements/$id';

  static const inventoryPriceHistory = '$inventory/price-history';
  static String inventoryPriceHistoryRecord(String id) =>
      '$inventoryPriceHistory/$id';

  static const barcodeGeminiLookup = '$inventory/barcode/lookup';

  static const inventoryLibrary = '$inventory/library';
  static const inventoryLibraryIndustries = '$inventoryLibrary/industries';
  static const inventoryLibraryCategories = '$inventoryLibrary/categories';
  static const inventoryLibraryBrands = '$inventoryLibrary/brands';
  static const inventoryLibraryItems = '$inventoryLibrary/items';

  static const sales = '/api/v1/sales';
  static const salesDocuments = '$sales/sales-documents';
  static const fixedAssetSales = '$sales/fixed-asset-sales';
  static String fixedAssetSale(String batchId) => '$fixedAssetSales/$batchId';
  static String salesDocument(String id) => '$salesDocuments/$id';
  static String salesDocumentLines(String id) => '${salesDocument(id)}/lines';
  static String salesDocumentLine(String id, String lineId) =>
      '${salesDocumentLines(id)}/$lineId';
  static String salesDocumentFinalize(String id) =>
      '${salesDocument(id)}/finalize';
  static String salesDocumentCancel(String id) => '${salesDocument(id)}/cancel';
  static String salesDocumentConvert(String id) =>
      '${salesDocument(id)}/convert';
  static String salesDocumentBrandSwap(String id) =>
      '${salesDocument(id)}/brand-swap';
  static String salesDocumentCloneWithAlternatives(String id) =>
      '${salesDocument(id)}/clone-with-alternatives';
  static String salesDocumentShare(String id) => '${salesDocument(id)}/share';
  static String salesDocumentNotify(String id) => '${salesDocument(id)}/notify';

  static String partyReminders(String id) => '$parties/$id/reminders';

  static const notifications = '/api/v1/notifications';
  static const notificationsStatus = '$notifications/status';

  /// Billing Baba AI: WhatsApp numbers allowed to use the assistant.
  static const whatsappNumbers = '/api/v1/whatsapp/numbers';
  static const whatsappLinkCode = '/api/v1/whatsapp/link-code';
  static String whatsappNumber(String id) => '/api/v1/whatsapp/numbers/$id';
  static const notificationsTest = '$notifications/test';

  static String paymentNotify(String id) => '${payment(id)}/notify';

  static const posSessions = '$sales/pos-sessions';
  static String posSession(String id) => '$posSessions/$id';
  static String posSessionDocuments(String id) =>
      '${posSession(id)}/sales-documents';

  static const accounting = '/api/v1/accounting';
  static const payments = '$accounting/payments';
  static const bankAccounts = '$accounting/bank-accounts';
  static const bankAccountBalances = '$accounting/bank-accounts/balances';
  static const accountTransfers = '$accounting/account-transfers';
  static const accountAdjustments = '$accounting/account-adjustments';

  static const loans = '/api/v1/loans';
  static const loanAccounts = '$loans/loan-accounts';
  static const loanTransactions = '$loans/loan-transactions';
  static String loanAccount(String id) => '$loanAccounts/$id';
  static String loanTransaction(String id) => '$loanTransactions/$id';
  static String payment(String id) => '$payments/$id';
  static String paymentAllocations(String id) => '${payment(id)}/allocations';
  static String paymentAllocation(String id, String allocationId) =>
      '${paymentAllocations(id)}/$allocationId';

  static const recycleBin = '/api/v1/recycle-bin';
  static String recycleBinEntity(String entityType, String entityId) =>
      '$recycleBin/$entityType/$entityId';
  static String recycleBinRestore(String entityType, String entityId) =>
      '${recycleBinEntity(entityType, entityId)}/restore';

  static const hiddenLedger = '/api/v1/hidden-ledger';
  static const hiddenLedgerEntries = '$hiddenLedger/entries';
  static String hiddenLedgerEntry(String id) => '$hiddenLedgerEntries/$id';
  static String hiddenLedgerPartySummary(String partyId) =>
      '$hiddenLedger/parties/$partyId/summary';
  static String hiddenLedgerRecoverFromSale(String partyId) =>
      '$hiddenLedger/parties/$partyId/recover-from-sale';

  static const purchases = '/api/v1/purchases';
  static const purchaseParseDocument = '$purchases/parse-document';
  static const purchaseDocuments = '$purchases/purchase-documents';
  static String purchaseDocument(String id) => '$purchaseDocuments/$id';
  static String purchaseDocumentLines(String id) =>
      '${purchaseDocument(id)}/lines';
  static String purchaseDocumentLine(String id, String lineId) =>
      '${purchaseDocumentLines(id)}/$lineId';
  static String purchaseDocumentFinalize(String id) =>
      '${purchaseDocument(id)}/finalize';
  static String purchaseDocumentCancel(String id) =>
      '${purchaseDocument(id)}/cancel';
  static String purchaseDocumentConvert(String id) =>
      '${purchaseDocument(id)}/convert';
  static String purchaseDocumentPaymentHistory(String id) =>
      '${purchaseDocument(id)}/payment-history';

  static const expenses = '$purchases/expenses';
  static String expense(String id) => '$expenses/$id';
  static const expenseCategories = '$purchases/expense-categories';
  static String expenseCategory(String id) => '$expenseCategories/$id';
  static const expenseItems = '$purchases/expense-items';
  static String expenseItem(String id) => '$expenseItems/$id';

  static const otherIncomeBase = '/api/v1/other-income';
  static const otherIncomes = '$otherIncomeBase/other-incomes';
  static String otherIncome(String id) => '$otherIncomes/$id';
  static const incomeCategories = '$otherIncomeBase/income-categories';
  static String incomeCategory(String id) => '$incomeCategories/$id';
  static const incomeItems = '$otherIncomeBase/income-items';
  static String incomeItem(String id) => '$incomeItems/$id';

  static const fixedAssetPurchases = '$purchases/fixed-asset-purchases';
  static String fixedAssetPurchase(String batchId) =>
      '$fixedAssetPurchases/$batchId';

  static const jobWork = '/api/v1/job-work';
  static const jobWorkOrders = '$jobWork/job-work-orders';
  static String jobWorkOrder(String id) => '$jobWorkOrders/$id';

  static const dashboard = '/api/v1/dashboard';

  static const exportsSheets = '/api/v1/exports/sheets';
  static const exportsTally = '/api/v1/exports/tally';

  static const reports = '/api/v1/reports';
  static const reportsSales = '$reports/sales';
  static const reportsPurchases = '$reports/purchases';
  static const reportsStockSummary = '$reports/stock-summary';
  static const reportsLowStock = '$reports/low-stock';
  static const reportsPartyOutstanding = '$reports/party-outstanding';
  static const reportsPartyStatement = '$reports/party-statement';
  static const reportsDayBook = '$reports/day-book';
  static const reportsAllTransactions = '$reports/all-transactions';
  static const reportsProfitLoss = '$reports/profit-loss';
  static const reportsGst = '$reports/gst';
  static const reportsGstHsnSummary = '$reportsGst/hsn-summary';
  static const reportsGstSacReport = '$reportsGst/sac-report';
  static const reportsGstGstr1 = '$reportsGst/gstr1';
  static const reportsGstGstr2 = '$reportsGst/gstr2';
  static const reportsGstGstr3b = '$reportsGst/gstr3b';
  static const reportsGstGstr9 = '$reportsGst/gstr9';
  static const reportsBillWiseProfit = '$reports/bill-wise-profit';
  static const reportsCashFlow = '$reports/cash-flow';
  static const reportsPartyWiseProfitLoss = '$reports/party-wise-profit-loss';
  static const reportsPartyReportByItem = '$reports/party-report-by-item';
  static const reportsSalePurchaseByParty = '$reports/sale-purchase-by-party';
  static const reportsSalePurchaseByPartyGroup =
      '$reports/sale-purchase-by-party-group';
  static const reportsItemReportByParty = '$reports/item-report-by-party';
  static const reportsItemWiseProfitLoss = '$reports/item-wise-profit-loss';
  static const reportsStockDetail = '$reports/stock-detail';
  static const reportsItemDetail = '$reports/item-detail';
  static const reportsSalePurchaseByItemCategory =
      '$reports/sale-purchase-by-item-category';
  static const reportsStockSummaryByItemCategory =
      '$reports/stock-summary-by-item-category';
  static const reportsItemCategoryWiseProfitLoss =
      '$reports/item-category-wise-profit-loss';
  static const reportsItemWiseDiscount = '$reports/item-wise-discount';
  static const reportsManufacturing = '$reports/manufacturing';
  static const reportsConsumption = '$reports/consumption';
  static const reportsStockTransfer = '$reports/stock-transfer';
  static const reportsBankStatement = '$reports/bank-statement';
  static const reportsBusinessBankStatement =
      '$reports/business/bank-statement';
  static const reportsTax = '$reports/tax';
  static const reportsTaxGstRegister = '$reportsTax/gst-register';
  static const reportsTaxGstRateSummary = '$reportsTax/gst-rate-summary';
  static const reportsTaxForm27eq = '$reportsTax/form-27eq';
  static const reportsTaxTcsReceivable = '$reportsTax/tcs-receivable';
  static const reportsTaxTdsPayable = '$reportsTax/tds-payable';
  static const reportsTaxTdsReceivable = '$reportsTax/tds-receivable';
  static const reportsTaxDeposits = '$reportsTax/deposits';
  static const reportsGstReport = '$reports/gst-report';
  static const reportsGstRateReport = '$reports/gst-rate-report';
  static const reportsForm27eq = '$reports/form-27eq';
  static const reportsTcsReceivable = '$reports/tcs-receivable';
  static const reportsTdsPayable = '$reports/tds-payable';
  static const reportsTdsReceivable = '$reports/tds-receivable';
  static const reportsExpenses = '$reports/expenses';
  static const reportsExpenseByCategory = '$reports/expense-by-category';
  static const reportsExpenseByItem = '$reports/expense-by-item';
  static const reportsSalePurchaseOrders = '$reports/sale-purchase-orders';
  static const reportsSalePurchaseOrderItems =
      '$reports/sale-purchase-order-items';
  static const reportsOtherIncome = '$reports/other-income';
  static const reportsOtherIncomeByCategory =
      '$reports/other-income-by-category';
  static const reportsOtherIncomeByItem = '$reports/other-income-by-item';
  static const reportsLoanStatement = '$reports/loan-statement';
  static const reportsTrialBalance = '$reports/trial-balance';
  static const reportsBalanceSheet = '$reports/balance-sheet';

  static const generatedDocuments = '/api/v1/generated-documents';
  static const generatedDocumentsLookup = '$generatedDocuments/lookup';
  static const generatedDocumentsEnsure = '$generatedDocuments/ensure';
  static String generatedDocumentUrl(String id) =>
      '$generatedDocuments/$id/url';
  static String generatedDocumentRegenerate(String id) =>
      '$generatedDocuments/$id/regenerate';

  static const collaboration = '/api/v1/collaboration';
  static const collaborationInvitations = '$collaboration/invitations';
  static const collaborationCompaniesShared = '$collaboration/companies/shared';
  static const collaborationCompaniesInvitations =
      '$collaboration/companies/invitations';
  static const collaborationMembers = '$collaboration/company-members';
  static String collaborationMember(String memberId) =>
      '$collaborationMembers/$memberId';
  static String collaborationReinvite(String invitationId) =>
      '$collaborationInvitations/reinvite/$invitationId';
  static String collaborationCancelInvitation(String invitationId) =>
      '$collaborationInvitations/$invitationId/cancel';
  static String collaborationInvitationByToken(String token) =>
      '$collaborationInvitations/$token';
  static String collaborationAcceptInvitation(String token) =>
      '$collaborationInvitations/$token/accept';
  static String collaborationRejectInvitation(String token) =>
      '$collaborationInvitations/$token/reject';
  static String collaborationLeaveCompany(String memberId) =>
      '$collaboration/company-members/$memberId/leave';

  static const subscription = '/api/v1/subscription';
  static const referrals = '/api/v1/referrals';
  static const referralsMe = '$referrals/me';
  static const referralsApply = '$referrals/apply';

  static const drive = '/api/v1/drive';
  static const driveMe = '$drive/me';
  static const driveFiles = '$drive/files';
  static const driveUsage = '$drive/usage';
  static const driveAccess = '$drive/access';
  static String driveFileUrl(String id) => '$driveFiles/$id/url';
  static String driveFile(String id) => '$driveFiles/$id';
  static const driveTree = '$drive/tree';
  static const driveFolders = '$drive/folders';
  static const driveTrash = '$drive/trash';
  static const driveTrashRestore = '$drive/trash/restore';
  static const driveTrashDelete = '$drive/trash/delete';
  static const driveTrashEmpty = '$drive/trash/empty';
  static String driveFolder(String id) => '$driveFolders/$id';
  static String driveFileCopy(String id) => '$driveFiles/$id/copy';
  static String driveMemberAccess(String accountId) =>
      '$driveAccess/$accountId';
  static const subscriptionPlans = '$subscription/plans';
  static const subscriptionCurrent = '$subscription/current';
  static const subscriptionHistory = '$subscription/history';
  static const subscriptionCreateOrder = '$subscription/create-order';
  static const subscriptionValidateCoupon = '$subscription/coupons/validate';
  static const subscriptionVerify = '$subscription/verify';
  static const subscriptionRefresh = '$subscription/refresh';
  static const subscriptionCancel = '$subscription/cancel';
  static const subscriptionAppleVerify = '$subscription/apple/verify';
  static const subscriptionAppleRestore = '$subscription/apple/restore';
  static const subscriptionAppleEligibility = '$subscription/apple/eligibility';

  static const paymentGateway = '/api/v1/payments';
  static const paymentGatewayCreateOrder = '$paymentGateway/create-order';
  static const paymentGatewayVerify = '$paymentGateway/verify';
  static String paymentGatewayStatus(String id) => '$paymentGateway/status/$id';
  static String paymentGatewayCheckoutOpen(String id) =>
      '$paymentGateway/checkout-open/$id';
}
