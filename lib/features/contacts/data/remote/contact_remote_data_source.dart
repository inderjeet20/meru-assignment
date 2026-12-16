import 'package:dio/dio.dart';

import '../../../../core/error/failures.dart';
import '../../domain/entities/contact.dart';
import 'contact_dto.dart';

typedef ContactPage = ({List<ContactDto> contacts, int total});

/// Server API. Every method throws a [Failure] on error.
abstract interface class ContactRemoteDataSource {
  Future<ContactPage> fetchPage({required int limit, required int skip});

  Future<List<ContactDto>> search(String query);

  Future<ContactDto> fetchOne(int id);

  /// Returns the id assigned by the server.
  Future<int> create(ContactDetails details);

  Future<void> update(int id, ContactDetails details);

  Future<void> delete(int id);
}

class DioContactRemoteDataSource implements ContactRemoteDataSource {
  DioContactRemoteDataSource(this._dio);

  final Dio _dio;
  CancelToken? _searchToken;

  static BaseOptions get defaultOptions => BaseOptions(
    baseUrl: 'https://dummyjson.com',
    connectTimeout: const Duration(seconds: 10),
    sendTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 10),
  );

  @override
  Future<ContactPage> fetchPage({required int limit, required int skip}) {
    return _request(
      () => _dio.get<Object?>(
        '/users',
        queryParameters: {
          'limit': limit,
          'skip': skip,
          'select': ContactDto.selectedFields,
        },
      ),
      (json) => (contacts: _list(json), total: json['total'] as int),
    );
  }

  @override
  Future<List<ContactDto>> search(String query) {
    _searchToken?.cancel();
    final token = _searchToken = CancelToken();
    return _request(
      () => _dio.get<Object?>(
        '/users/search',
        queryParameters: {'q': query, 'select': ContactDto.selectedFields},
        cancelToken: token,
      ),
      _list,
    );
  }

  @override
  Future<ContactDto> fetchOne(int id) => _request(
    () => _dio.get<Object?>(
      '/users/$id',
      queryParameters: {'select': ContactDto.selectedFields},
    ),
    ContactDto.fromJson,
  );

  @override
  Future<int> create(ContactDetails details) => _request(
    () => _dio.post<Object?>(
      '/users/add',
      data: ContactDto.toRequestJson(details),
    ),
    (json) => json['id'] as int,
  );

  @override
  Future<void> update(int id, ContactDetails details) => _request(
    () => _dio.put<Object?>(
      '/users/$id',
      data: ContactDto.toRequestJson(details),
    ),
    (_) {},
  );

  @override
  Future<void> delete(int id) =>
      _request(() => _dio.delete<Object?>('/users/$id'), (_) {});

  List<ContactDto> _list(Map<String, dynamic> json) => [
    for (final user in json['users'] as List<dynamic>)
      ContactDto.fromJson(user as Map<String, dynamic>),
  ];

  Future<T> _request<T>(
    Future<Response<Object?>> Function() send,
    T Function(Map<String, dynamic> json) parse,
  ) async {
    try {
      final response = await send();
      return parse(response.data! as Map<String, dynamic>);
    } on DioException catch (error) {
      throw _toFailure(error);
    } on TypeError {
      // Includes a missing body and, for example, an HTML captive-portal page.
      throw const ParseFailure();
    }
  }

  Failure _toFailure(DioException error) {
    final status = error.response?.statusCode;
    return switch (error.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout ||
      DioExceptionType.transformTimeout => const TimeoutFailure(),
      DioExceptionType.cancel => const CancelledFailure(),
      DioExceptionType.connectionError => const NetworkFailure(),
      DioExceptionType.badResponse when status == 404 =>
        const NotFoundFailure(),
      // 408 and 429 are temporary, so they are retried like server errors.
      DioExceptionType.badResponse
          when status != null &&
              status >= 400 &&
              status < 500 &&
              status != 408 &&
              status != 429 =>
        RejectedFailure(status),
      DioExceptionType.badResponse => ServerFailure(status),
      DioExceptionType.badCertificate ||
      DioExceptionType.unknown => const NetworkFailure(),
    };
  }
}
