import '../entities/contact.dart';

/// Reads always come from local storage. The `fetch`/`search`/`refresh`
/// methods only copy server data into that storage.
abstract interface class ContactRepository {
  Stream<List<Contact>> watchContacts({required int limit});

  Stream<List<Contact>> watchSearch(String query);

  /// Emits null once the contact has been deleted.
  Stream<Contact?> watchContact(int id);

  /// Caches one page (starting at 1). Returns whether the server has more.
  Future<bool> fetchPage(int page, {required int pageSize});

  /// Caches server matches for [query], cancelling any earlier search.
  Future<void> searchRemote(String query);

  Future<void> refreshContact(int id);

  Future<int> createContact(ContactDetails details);

  Future<void> updateContact(int id, ContactDetails details);

  Future<void> deleteContact(int id);
}
