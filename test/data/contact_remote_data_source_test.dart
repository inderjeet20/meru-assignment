import 'dart:convert';
import 'dart:typed_data';

import 'package:contacts_manager/core/error/failures.dart';
import 'package:contacts_manager/features/contacts/data/remote/contact_dto.dart';
import 'package:contacts_manager/features/contacts/data/remote/contact_remote_data_source.dart';
import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class StubAdapter implements HttpClientAdapter {
  StubAdapter(this.respond);

  final ResponseBody Function(RequestOptions options) respond;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => respond(options);

  @override
  void close({bool force = false}) {}
}

DioContactRemoteDataSource source(
  ResponseBody Function(RequestOptions options) respond,
) => DioContactRemoteDataSource(
  Dio(DioContactRemoteDataSource.defaultOptions)
    ..httpClientAdapter = StubAdapter(respond),
);

ResponseBody json(Object body, [int status = 200]) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

void main() {
  test('parses a page and tolerates missing or odd fields', () async {
    final remote = source(
      (_) => json({
        'total': 1,
        'users': [
          {'id': 5, 'firstName': '  Sam ', 'lastName': null, 'address': 'x'},
        ],
      }),
    );

    final page = await remote.fetchPage(limit: 20, skip: 0);

    final contact = page.contacts.single;
    expect(contact.id, 5);
    expect(contact.details.fullName, 'Sam');
    expect(contact.details.email, isEmpty);
    expect(contact.details.city, isEmpty);
  });

  test('requests only the fields the app stores', () async {
    late RequestOptions sent;
    final remote = source((options) {
      sent = options;
      return json({'total': 0, 'users': <Object>[]});
    });

    await remote.fetchPage(limit: 20, skip: 40);

    expect(sent.queryParameters['select'], ContactDto.selectedFields);
    expect(sent.queryParameters['skip'], 40);
  });

  for (final (status, matcher) in [
    (404, isA<NotFoundFailure>()),
    (400, isA<RejectedFailure>()),
    (429, isA<ServerFailure>()),
    (500, isA<ServerFailure>()),
  ]) {
    test('maps HTTP $status to a typed failure', () async {
      final remote = source((_) => json({'message': 'no'}, status));

      await expectLater(remote.delete(1), throwsA(matcher));
    });
  }

  test('create and update send the nested body the API expects', () async {
    final sent = <RequestOptions>[];
    final remote = source((options) {
      sent.add(options);
      return json({'id': 209}, 201);
    });
    const details = ContactDetails(firstName: 'Ada', city: 'London');

    expect(await remote.create(details), 209);
    await remote.update(7, details);

    expect(sent.map((o) => '${o.method} ${o.path}'), [
      'POST /users/add',
      'PUT /users/7',
    ]);
    expect((sent.first.data as Map)['address'], {
      'address': '',
      'city': 'London',
    });
  });

  test('a new search cancels the one still running', () async {
    final tokens = <CancelToken>[];
    final remote = source((options) {
      tokens.add(options.cancelToken!);
      return json({'users': <Object>[]});
    });

    await remote.search('a');
    await remote.search('ab');

    expect(tokens.map((t) => t.isCancelled), [true, false]);
  });

  test('maps a timeout and a lost connection', () async {
    for (final (type, matcher) in [
      (DioExceptionType.receiveTimeout, isA<TimeoutFailure>()),
      (DioExceptionType.connectionError, isA<NetworkFailure>()),
    ]) {
      final remote = source(
        (options) => throw DioException(requestOptions: options, type: type),
      );

      await expectLater(remote.fetchOne(1), throwsA(matcher));
    }
  });

  test('a non-JSON response is a parse failure', () async {
    final remote = source(
      (_) => ResponseBody.fromString('<html>wifi login</html>', 200),
    );

    await expectLater(remote.fetchOne(1), throwsA(isA<ParseFailure>()));
  });
}
