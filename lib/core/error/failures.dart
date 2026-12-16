/// Typed errors that cross layer boundaries. The data layer maps library
/// exceptions (dio, parsing) onto these so upper layers never see them.
sealed class Failure implements Exception {
  const Failure(this.message);

  /// Human readable text that is safe to show to the user.
  final String message;

  @override
  String toString() => message;
}

final class NetworkFailure extends Failure {
  const NetworkFailure() : super('No internet connection.');
}

final class TimeoutFailure extends Failure {
  const TimeoutFailure() : super('The server took too long to respond.');
}

final class ServerFailure extends Failure {
  const ServerFailure(int? statusCode)
    : super('Server error (${statusCode ?? 'unknown'}).');
}

/// The server refused the request (4xx). Retrying it unchanged cannot help.
final class RejectedFailure extends Failure {
  const RejectedFailure(int statusCode)
    : super('The server rejected the request ($statusCode).');
}

final class NotFoundFailure extends Failure {
  const NotFoundFailure() : super('This contact no longer exists.');
}

final class ParseFailure extends Failure {
  const ParseFailure() : super('The server sent an unexpected response.');
}

/// A request that was superseded, for example by a newer search.
final class CancelledFailure extends Failure {
  const CancelledFailure() : super('Request cancelled.');
}

final class InvalidContactFailure extends Failure {
  const InvalidContactFailure(super.message);
}
