import '../entities/announcement.dart';

abstract interface class AnnouncementPort {
  bool get configured;
  DateTime? get syncedAt;
  Future<AnnouncementFeed?> cached();
  Future<AnnouncementFeed> refresh();
}
