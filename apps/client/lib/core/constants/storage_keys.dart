/// Secure storage and preference keys.
abstract final class StorageKeys {
  static const accessToken = 'access_token';
  static const refreshToken = 'refresh_token';
  static const selectedBusinessId = 'selected_business_id';
  static const accountPhone = 'account_phone';

  /// Set when the server says the signed-in account was deleted (from another
  /// device). Kept until local data is wiped and the user has seen the notice,
  /// so an app restart in between still finishes both.
  static const accountDeletedNotice = 'account_deleted_notice';

  /// Set when this device was signed out because the account was scheduled
  /// for deletion; the login screen explains it once.
  static const accountDeletionPendingNotice = 'account_deletion_pending_notice';

  /// Survives logout — used for login greeting ("Welcome" vs "Welcome Back").
  static const hasLoggedInBefore = 'has_logged_in_before';
  static const cachedBusinesses = 'cached_businesses';

  /// Last server-verified plan, so a paid user stays unlocked when the app
  /// opens offline. Cleared on logout and account deletion.
  static const cachedEntitlements = 'cached_entitlements';

  /// Server-signed offline licence and the device time it was received, as
  /// one JSON value (secure storage). See LicenceStore.
  static const signedLicenceToken = 'signed_licence_token';

  /// Latest device time the app has seen; only moves forward. Survives logout.
  static const licenceLatestSeen = 'licence_latest_seen';
  static const cachedBusinessesAccountId = 'cached_businesses_account_id';
  static const cachedProfile = 'cached_profile';
  static const lastOpenedBusinessId = 'last_opened_business_id';
  static const pendingBusinessCreates = 'pending_business_creates';
  static const cachedBusinessProfile = 'cached_business_profile';

  /// Per-business cloud sync preference on the company list (`on` / `off`).
  static const companyListSyncByBusinessId = 'company_list_sync_by_business_id';

  /// Business ids the user marked inactive on the company list.
  static const companyListInactiveBusinessIds =
      'company_list_inactive_business_ids';
  static const bulkItemsUpdateCalloutDismissed =
      'bulk_items_update_callout_dismissed';
  static const sidebarCollapsed = 'sidebar_collapsed';
  static const sidebarExpandedSections = 'sidebar_expanded_sections';
  static const cachedParties = 'cached_parties';
  static const partyLocalExtensions = 'party_local_extensions';
  static const pendingPartyOperations = 'pending_party_operations';
  static const partyListFilter = 'party_list_filter';
  static const partyContactImportBannerDismissed =
      'party_contact_import_banner_dismissed';
  static const selectedPartyId = 'selected_party_id';
  static const partyGroupNames = 'party_group_names';
  static const partyDetailUpperPaneRatio = 'party_detail_upper_pane_ratio';
  static const localItemTierPrices = 'local_item_tier_prices';
  static const localItemSuppliers = 'local_item_suppliers';

  /// Marks one-time migration from [localItemSuppliers] SharedPreferences cache.
  static String itemSuppliersMigratedFor(String businessId) =>
      'item_suppliers_migrated_$businessId';

  /// Marks one-time migration from [localItemTierPrices] SharedPreferences cache.
  static String itemTierPricesMigratedFor(String businessId) =>
      'item_tier_prices_migrated_$businessId';
  static const saleLineItemColumnVisibility =
      'sale_line_item_column_visibility';
  static const saleInvoiceTableColumnVisibility =
      'sale_invoice_table_column_visibility';
  static const transactionTableColumnWidths = 'transaction_table_column_widths';
  static const itemSettings = 'item_settings';
  static const expiryTrackingSettings = 'expiry_tracking_settings';
  static const generalSettings = 'general_settings';
  static const partySettings = 'party_settings';
  static const accountingSettings = 'accounting_settings';
  static const gstTaxSettings = 'gst_tax_settings';
  static const gstTaxCatalogSeeded = 'gst_tax_catalog_seeded';
  static const lastLocalBackupAt = 'last_local_backup_at';
  static const autoBackupLastError = 'auto_backup_last_error';

  /// Device-local (never synced): folder chosen for automatic backups.
  static const backupFolderPath = 'backup_folder_path';

  /// macOS security-scoped bookmark for [backupFolderPath].
  static const backupFolderBookmark = 'backup_folder_bookmark';

  /// How many automatic backups to keep per business in the chosen folder.
  static const backupKeepCount = 'backup_keep_count';
  static const saleInvoiceSettings = 'sale_invoice_settings';
  static const dashboardTasks = 'dashboard_tasks';

  /// Marks one-time migration from [dashboardTasks] SharedPreferences cache.
  static String dashboardTasksMigratedFor(String businessId) =>
      'dashboard_tasks_migrated_$businessId';

  static const dashboardSideWidgets = 'dashboard_side_widgets';
  static const dashboardSnapshots = 'dashboard_snapshots';
  static const barcodeImportDraft = 'barcode_import_draft';
  static const printSettings = 'print_settings';
  static const whatsappSettings = 'whatsapp_settings';
  static const transactionMessageSettings = 'transaction_message_settings';
  static const partyReminderSchedule = 'party_reminder_schedule';
  static const recentSearchPageIds = 'recent_search_page_ids';
  static const collaborationMembers = 'collaboration_members';
  static const collaborationInvitations = 'collaboration_invitations';
  static const mobileMenuExpandedSection = 'mobile_menu_expanded_section';
  static const notificationFilter = 'notification_filter';
  static const notificationPermissionAsked = 'notification_permission_asked';
  static const notificationPermissionDenied = 'notification_permission_denied';

  static String notificationPreferencesFor(String businessId) =>
      'notification_preferences_$businessId';

  static String scheduledRemindersFor(String businessId) =>
      'scheduled_reminders_$businessId';

  /// Per-business app passcode hash (salt + sha256) — secure storage only.
  static String appPasscodeHashFor(String businessId) =>
      'app_passcode_hash_$businessId';

  /// Which passcode protections are on for this device — secure storage only,
  /// never synced.
  static String devicePasscodeSettingsFor(String businessId) =>
      'device_passcode_settings_$businessId';

  /// Stable install-lifetime sync device id (UUID).
  static const syncDeviceId = 'sync_device_id';

  /// Device trust for "Remember for 30 days" — survives logout.
  static const deviceTrustToken = 'device_trust_token';
  static const deviceTrustPhone = 'device_trust_phone';
  static const deviceTrustExpiresAt = 'device_trust_expires_at';

  /// Legacy global keys — migrated to per-business keys on first read.
  static const syncPullCursor = 'sync_pull_cursor';
  static const syncBootstrappedAt = 'sync_bootstrapped_at';
  static const syncLastServerSchemaVersion = 'sync_last_server_schema_version';

  static const syncLocalSchemaVersion = 'sync_local_schema_version';

  static String syncPullCursorFor(String businessId) =>
      'sync_pull_cursor_$businessId';

  /// JSON list of payments saved offline that the server has not confirmed.
  static String pendingPaymentsFor(String businessId) =>
      'pending_payments_$businessId';

  /// `<appVersion>|<iso8601>` of the last successful device registration.
  static String syncDeviceRegisteredFor(String businessId) =>
      'sync_device_registered_$businessId';

  static String syncBootstrappedAtFor(String businessId) =>
      'sync_bootstrapped_at_$businessId';

  static String syncLastServerSchemaVersionFor(String businessId) =>
      'sync_last_server_schema_version_$businessId';

  /// ISO-8601 timestamp when stock_levels pull was first reconciled for a business.
  static String syncStockLevelsReconciledAtFor(String businessId) =>
      'sync_stock_levels_reconciled_at_$businessId';

  /// Per-business local POS session id used while offline.
  static String localPosSessionId(String businessId) =>
      'local_pos_session_$businessId';

  static String nazdikwalaIntegrationStatusFor(String businessId) =>
      'nazdikwala_integration_status_$businessId';

  /// Online order ids the user closed from the Nazdikwala new-order pop-up.
  static String nazdikwalaDismissedOrderPopupsFor(String businessId) =>
      'nazdikwala_dismissed_order_popups_$businessId';

  /// Nazdikwala online orders that already raised an in-app notification.
  static String nazdikwalaNotifiedOrderIdsFor(String businessId) =>
      'nazdikwala_notified_order_ids_$businessId';

  static String nazdikwalaSeenNotificationIdsFor(String businessId) =>
      'nazdikwala_seen_notification_ids_$businessId';
}
