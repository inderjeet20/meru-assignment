import 'package:equatable/equatable.dart';

import '../../domain/entities/contact.dart';

/// A DummyJSON user, reduced to the fields this app uses. Every field except
/// `id` is treated as optional.
class ContactDto extends Equatable {
  const ContactDto({
    required this.id,
    required this.details,
    this.avatarUrl = '',
    this.birthDate = '',
  });

  factory ContactDto.fromJson(Map<String, dynamic> json) {
    final address = _object(json['address']);
    final company = _object(json['company']);
    return ContactDto(
      id: json['id'] as int,
      avatarUrl: _string(json['image']),
      birthDate: _string(json['birthDate']),
      details: ContactDetails(
        firstName: _string(json['firstName']),
        lastName: _string(json['lastName']),
        email: _string(json['email']),
        phone: _string(json['phone']),
        company: _string(company['name']),
        jobTitle: _string(company['title']),
        address: _string(address['address']),
        city: _string(address['city']),
      ),
    );
  }

  /// Limits responses to what we store. Without it the API also returns
  /// passwords and bank details.
  static const selectedFields =
      'firstName,lastName,email,phone,image,birthDate,address,company';

  final int id;
  final ContactDetails details;
  final String avatarUrl;
  final String birthDate;

  /// Request body for create and update.
  static Map<String, dynamic> toRequestJson(ContactDetails details) => {
    'firstName': details.firstName,
    'lastName': details.lastName,
    'email': details.email,
    'phone': details.phone,
    'address': {'address': details.address, 'city': details.city},
    'company': {'name': details.company, 'title': details.jobTitle},
  };

  static String _string(Object? value) => value is String ? value.trim() : '';

  static Map<String, dynamic> _object(Object? value) =>
      value is Map<String, dynamic> ? value : const {};

  @override
  List<Object?> get props => [id, details, avatarUrl, birthDate];
}
