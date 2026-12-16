import '../../../../core/error/failures.dart';
import '../entities/contact.dart';
import '../repositories/contact_repository.dart';
import '../validation/contact_validators.dart';

class WatchContacts {
  const WatchContacts(this._repository);
  final ContactRepository _repository;

  Stream<List<Contact>> call({required int limit}) =>
      _repository.watchContacts(limit: limit);
}

class FetchContactsPage {
  const FetchContactsPage(this._repository);
  final ContactRepository _repository;

  Future<bool> call(int page, {required int pageSize}) =>
      _repository.fetchPage(page, pageSize: pageSize);
}

class SearchContacts {
  const SearchContacts(this._repository);
  final ContactRepository _repository;

  /// Matches in local storage. Updates as [fetchRemote] adds rows.
  Stream<List<Contact>> watch(String query) => _repository.watchSearch(query);

  Future<void> fetchRemote(String query) => _repository.searchRemote(query);
}

class WatchContact {
  const WatchContact(this._repository);
  final ContactRepository _repository;

  Stream<Contact?> call(int id) => _repository.watchContact(id);
}

class RefreshContact {
  const RefreshContact(this._repository);
  final ContactRepository _repository;

  Future<void> call(int id) => _repository.refreshContact(id);
}

/// Creates a contact when [id] is null, otherwise updates it.
class SaveContact {
  const SaveContact(this._repository);
  final ContactRepository _repository;

  Future<int> call(ContactDetails details, {int? id}) async {
    final clean = details.trimmed();
    final error =
        ContactValidators.firstName(clean.firstName) ??
        ContactValidators.lastName(clean.lastName) ??
        ContactValidators.email(clean.email) ??
        ContactValidators.phone(clean.phone);
    if (error != null) throw InvalidContactFailure(error);

    if (id == null) return _repository.createContact(clean);
    await _repository.updateContact(id, clean);
    return id;
  }
}

class DeleteContact {
  const DeleteContact(this._repository);
  final ContactRepository _repository;

  Future<void> call(int id) => _repository.deleteContact(id);
}
