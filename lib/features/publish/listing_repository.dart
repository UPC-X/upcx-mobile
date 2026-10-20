import '../../core/api/upcx_api.dart';
import '../../core/models/models.dart';
import 'publish_draft.dart';

/// Calls the listing endpoints used by the publish flow and "Mis avisos".
class ListingRepository {
  ListingRepository(this.api);

  final UpcxApi api;

  Future<Meta> meta() async =>
      Meta.fromJson(Map<String, dynamic>.from(await api.call('/meta') as Map));

  Future<Listing> fetch(String id) async => Listing.fromJson(
    Map<String, dynamic>.from(await api.call('/listings/$id') as Map),
  );

  /// Uploads the local photos, then creates the listing or updates [listingId].
  /// Returns the listing id.
  Future<String> save(PublishDraft draft, {String? listingId}) async {
    final ids = <String>[];
    for (final photo in draft.photos) {
      ids.add(photo.imageId ?? await api.upload(photo.path!));
    }
    final body = draft.toJson(ids);
    if (listingId != null) {
      await api.call('/listings/$listingId', method: 'PUT', body: body);
      return listingId;
    }
    final data = await api.call('/listings', method: 'POST', body: body) as Map;
    return data['id'] as String;
  }

  Future<List<Listing>> mine() async {
    final data = await api.call('/me/listings') as List;
    return [
      for (final item in data)
        Listing.fromJson(Map<String, dynamic>.from(item as Map)),
    ];
  }

  Future<Listing> setStatus(String id, String status) async => Listing.fromJson(
    Map<String, dynamic>.from(
      await api.call(
        '/listings/$id/status',
        method: 'PUT',
        body: {'status': status},
      ) as Map,
    ),
  );

  /// Withdraws the listing; the API keeps it as withdrawn.
  Future<Listing> withdraw(String id) async => Listing.fromJson(
    Map<String, dynamic>.from(
      await api.call('/listings/$id', method: 'DELETE') as Map,
    ),
  );
}
