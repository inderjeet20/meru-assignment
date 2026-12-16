import 'package:contacts_manager/core/error/failures.dart';
import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';
import 'package:contacts_manager/features/contacts/domain/repositories/contact_repository.dart';
import 'package:contacts_manager/features/contacts/domain/usecases/contact_usecases.dart';
import 'package:contacts_manager/features/contacts/domain/validation/contact_validators.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/fakes.dart';

class MockRepository extends Mock implements ContactRepository {}

void main() {
  late MockRepository repository;
  late SaveContact save;

  setUp(() {
    repository = MockRepository();
    save = SaveContact(repository);
  });

  test('trims input before creating', () async {
    when(() => repository.createContact(ada)).thenAnswer((_) async => 1);

    final id = await save(
      const ContactDetails(
        firstName: ' Ada ',
        lastName: 'Lovelace',
        email: ' ada@example.com',
        phone: '+44 20 7946 0958 ',
      ),
    );

    expect(id, 1);
  });

  test('updates when an id is given', () async {
    when(() => repository.updateContact(4, ada)).thenAnswer((_) async {});

    expect(await save(ada, id: 4), 4);
    verify(() => repository.updateContact(4, ada)).called(1);
  });

  test('invalid details never reach the repository', () async {
    await expectLater(
      save(const ContactDetails(firstName: 'Ada', email: 'nope')),
      throwsA(isA<InvalidContactFailure>()),
    );
    verifyZeroInteractions(repository);
  });

  test('validators', () {
    expect(ContactValidators.firstName('  '), isNotNull);
    expect(ContactValidators.firstName('Zoë-Ann 李'), isNull);
    expect(ContactValidators.firstName('a' * 51), isNotNull);

    for (final email in ['a@b.co', 'first.last+x@sub.example.org']) {
      expect(ContactValidators.email(email), isNull, reason: email);
    }
    for (final email in ['', 'a@b', 'a b@c.com', 'a@@c.com', 'a..b@c.com']) {
      expect(ContactValidators.email(email), isNotNull, reason: email);
    }

    for (final phone in ['+81 965-431-3024', '(020) 7946.0958', '9876543210']) {
      expect(ContactValidators.phone(phone), isNull, reason: phone);
    }
    for (final phone in ['', '12345', 'call me', '98+7654321', '1' * 16]) {
      expect(ContactValidators.phone(phone), isNotNull, reason: phone);
    }
  });
}
