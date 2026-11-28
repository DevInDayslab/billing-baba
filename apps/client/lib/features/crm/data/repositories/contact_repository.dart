import 'package:billing_baba/core/sync/models/sync_job.dart';
import 'package:billing_baba/core/sync/queue/sync_queue.dart';
import 'package:billing_baba/features/crm/data/sources/contact_local_source.dart';
import 'package:billing_baba/features/crm/data/sources/contact_remote_source.dart';
import 'package:billing_baba/features/crm/domain/models/contact.dart';
import 'package:billing_baba/features/crm/domain/models/contact_activity.dart';
import 'package:billing_baba/features/licensing/domain/license_mutation_gate.dart';

class ContactRepository {
  ContactRepository({
    required this._local,
    required this._remote,
    required this._syncQueue,
  });

  final ContactLocalSource _local;
  final ContactRemoteSource _remote;
  final SyncQueue _syncQueue;

  ContactRemoteSource get remote => _remote;

  ContactLocalSource get local => _local;

  String? readBusinessId() => _local.readBusinessId();

  Stream<List<Contact>> watchContacts(String businessId) =>
      _local.watchContacts(businessId);

  Future<List<Contact>> getContacts(String businessId) =>
      _local.getContacts(businessId);

  Future<Contact?> getContactById(String businessId, String contactId) =>
      _local.getContactById(businessId, contactId);

  Stream<List<ContactActivity>> watchActivities(
    String businessId,
    String contactId,
  ) => _local.watchActivities(businessId, contactId);

  Future<Contact> saveContact(
    Contact contact, {
    required String operation,
  }) async {
    assertLicensedMutation();
    await _local.upsertContact(contact);
    await _enqueue(
      businessId: contact.businessId,
      entityType: 'contacts',
      entityId: contact.id,
      operation: operation,
      payload: contact.toJson(),
    );
    return contact;
  }

  Future<ContactActivity> saveActivity(
    ContactActivity activity, {
    required String operation,
  }) async {
    assertLicensedMutation();
    await _local.upsertActivity(activity);
    await _enqueue(
      businessId: activity.businessId,
      entityType: 'contact_activities',
      entityId: activity.id,
      operation: operation,
      payload: activity.toJson(),
    );
    return activity;
  }

  Future<void> _enqueue({
    required String businessId,
    required String entityType,
    required String entityId,
    required String operation,
    required Map<String, dynamic> payload,
  }) {
    return _syncQueue.enqueueRowMutation(
      businessId: businessId,
      entityType: entityType,
      entityId: entityId,
      operation: SyncQueueOperation.fromWire(operation),
      payload: payload,
    );
  }
}
