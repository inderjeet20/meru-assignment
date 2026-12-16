import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/error/failures.dart';
import '../../domain/entities/contact.dart';
import '../../domain/usecases/contact_usecases.dart';

class ContactDetailState extends Equatable {
  const ContactDetailState({this.isLoading = true, this.contact});

  final bool isLoading;

  /// Null after loading means the contact does not exist.
  final Contact? contact;

  @override
  List<Object?> get props => [isLoading, contact];
}

class ContactDetailCubit extends Cubit<ContactDetailState> {
  ContactDetailCubit({
    required this.contactId,
    required this._watchContact,
    required this._refreshContact,
    required this._deleteContact,
  }) : super(const ContactDetailState());

  final int contactId;
  final WatchContact _watchContact;
  final RefreshContact _refreshContact;
  final DeleteContact _deleteContact;
  StreamSubscription<Contact?>? _subscription;

  void start() {
    _subscription = _watchContact(contactId).listen(
      (contact) => emit(ContactDetailState(isLoading: false, contact: contact)),
    );
    unawaited(_refresh());
  }

  Future<void> delete() => _deleteContact(contactId);

  /// Best effort: the cached copy is already on screen.
  Future<void> _refresh() async {
    try {
      await _refreshContact(contactId);
    } on Failure {
      // Offline or server trouble; keep showing the cached copy.
    }
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
