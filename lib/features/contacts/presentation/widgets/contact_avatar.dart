import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/entities/contact.dart';

/// Photo, cached so it also shows offline, with initials as the fallback.
class ContactAvatar extends StatelessWidget {
  const ContactAvatar(this.contact, {super.key, this.radius = 24});

  final Contact contact;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final initials = CircleAvatar(
      radius: radius,
      child: Text(
        _initials,
        // The circle does not grow with the system font size.
        textScaler: TextScaler.noScaling,
      ),
    );
    if (contact.avatarUrl.isEmpty) return initials;

    return CachedNetworkImage(
      imageUrl: contact.avatarUrl,
      imageBuilder: (_, image) =>
          CircleAvatar(radius: radius, backgroundImage: image),
      placeholder: (_, _) => initials,
      errorWidget: (_, _, _) => initials,
    );
  }

  String get _initials {
    final details = contact.details;
    final letters = [details.firstName, details.lastName]
        .where((part) => part.isNotEmpty)
        // `characters` keeps emoji and accented letters in one piece.
        .map((part) => part.characters.first.toUpperCase())
        .join();
    return letters.isEmpty ? '?' : letters;
  }
}
