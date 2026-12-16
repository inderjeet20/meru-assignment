import 'package:equatable/equatable.dart';

enum SyncStatus { synced, pending, failed }

/// The fields a user can edit.
class ContactDetails extends Equatable {
  const ContactDetails({
    this.firstName = '',
    this.lastName = '',
    this.email = '',
    this.phone = '',
    this.company = '',
    this.jobTitle = '',
    this.address = '',
    this.city = '',
  });

  final String firstName;
  final String lastName;
  final String email;
  final String phone;
  final String company;
  final String jobTitle;
  final String address;
  final String city;

  String get fullName =>
      [firstName, lastName].where((part) => part.isNotEmpty).join(' ');

  ContactDetails trimmed() => ContactDetails(
    firstName: firstName.trim(),
    lastName: lastName.trim(),
    email: email.trim(),
    phone: phone.trim(),
    company: company.trim(),
    jobTitle: jobTitle.trim(),
    address: address.trim(),
    city: city.trim(),
  );

  @override
  List<Object?> get props => [
    firstName,
    lastName,
    email,
    phone,
    company,
    jobTitle,
    address,
    city,
  ];
}

class Contact extends Equatable {
  const Contact({
    required this.id,
    required this.details,
    this.avatarUrl = '',
    this.birthDate = '',
    this.syncStatus = SyncStatus.synced,
  });

  /// Local database id. Stable for the life of the record, unlike the server
  /// id, which does not exist until a new contact has been synced.
  final int id;
  final ContactDetails details;
  final String avatarUrl;
  final String birthDate;
  final SyncStatus syncStatus;

  @override
  List<Object?> get props => [id, details, avatarUrl, birthDate, syncStatus];
}
