/// Every location in the app, so no screen builds path strings by hand.
abstract final class Routes {
  static const contacts = '/';
  static const newContact = '/contacts/new';
  static const contactPattern = '/contacts/:id';
  static const editPattern = '/contacts/:id/edit';
  static const syncQueue = '/sync';

  static String contact(int id) => '/contacts/$id';
  static String edit(int id) => '/contacts/$id/edit';
}
