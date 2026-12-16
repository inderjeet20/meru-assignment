import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/error/failures.dart';
import '../../domain/entities/contact.dart';
import '../../domain/usecases/contact_usecases.dart';

enum FormStatus { loading, notFound, editing, saving, saved }

class ContactFormState extends Equatable {
  const ContactFormState(
    this.status, {
    this.initial = const ContactDetails(),
    this.error,
  });

  final FormStatus status;

  /// What the fields start with.
  final ContactDetails initial;
  final String? error;

  @override
  List<Object?> get props => [status, initial, error];
}

class ContactFormCubit extends Cubit<ContactFormState> {
  ContactFormCubit({
    required this.contactId,
    required this._watchContact,
    required this._saveContact,
  }) : super(const ContactFormState(FormStatus.loading));

  /// Null when creating.
  final int? contactId;
  final WatchContact _watchContact;
  final SaveContact _saveContact;

  Future<void> load() async {
    final id = contactId;
    if (id == null) {
      emit(const ContactFormState(FormStatus.editing));
      return;
    }
    final contact = await _watchContact(id).first;
    if (isClosed) return;
    emit(
      contact == null
          ? const ContactFormState(FormStatus.notFound)
          : ContactFormState(FormStatus.editing, initial: contact.details),
    );
  }

  Future<void> save(ContactDetails details) async {
    // A second tap arrives while saving (or after), and is ignored.
    if (state.status != FormStatus.editing) return;
    final initial = state.initial;
    emit(ContactFormState(FormStatus.saving, initial: initial));
    try {
      await _saveContact(details, id: contactId);
      if (!isClosed) {
        emit(ContactFormState(FormStatus.saved, initial: initial));
      }
    } on Failure catch (failure) {
      if (!isClosed) {
        emit(
          ContactFormState(
            FormStatus.editing,
            initial: initial,
            error: failure.message,
          ),
        );
      }
    }
  }
}
