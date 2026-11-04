import 'dart:async';

import '../../core/api/upcx_api.dart';
import '../../core/models/models.dart';
import 'publish_draft.dart';

class ListingPage {
  const ListingPage(this.items, this.total);
  final List<Listing> items;
  final int total;
}

/// Calls the listing endpoints used by the publish flow and "Mis avisos".
class ListingRepository {
  ListingRepository(this.api);

  final UpcxApi api;
  final _uploaded = <PhotoSlot, String>{};
  final _uploading = <PhotoSlot, Future<String>>{};
  final uploadErrors = <PhotoSlot, String>{};
  int _activeUploads = 0;
  final _slots = <Completer<void>>[];
  bool isUploading(PhotoSlot photo) => _uploading.containsKey(photo);
  // Only what this draft just sent; a listing's existing photos need no mark.
  bool isUploaded(PhotoSlot photo) => _uploaded.containsKey(photo);

  /// Selection and Publish share the same task; a retry keeps every successful ID.
  Future<String> uploadPhoto(PhotoSlot photo) {
    final existing = photo.imageId ?? _uploaded[photo];
    if (existing != null) return Future.value(existing);
    return _uploading[photo] ??= _uploadPhoto(photo).whenComplete(() {
      _uploading.remove(photo);
    });
  }

  Future<String> _uploadPhoto(PhotoSlot photo) async {
    uploadErrors.remove(photo);
    if (_activeUploads >= 2) {
      final slot = Completer<void>();
      _slots.add(slot);
      await slot.future;
    } else {
      _activeUploads++;
    }
    try {
      final id = await api.upload(photo.path!);
      _uploaded[photo] = id;
      return id;
    } catch (error) {
      uploadErrors[photo] = userMessage(error);
      rethrow;
    } finally {
      if (_slots.isEmpty) {
        _activeUploads--;
      } else {
        _slots.removeAt(0).complete();
      }
    }
  }

  Future<Meta> meta() async =>
      Meta.fromJson(Map<String, dynamic>.from(await api.metadata() as Map));

  Future<Listing> fetch(String id) async => Listing.fromJson(
    Map<String, dynamic>.from(await api.call('/listings/$id') as Map),
  );

  /// Uploads the local photos, then creates the listing or updates [listingId].
  /// Returns the listing id.
  Future<String> save(PublishDraft draft, {String? listingId}) async {
    final ids = await Future.wait(draft.photos.map(uploadPhoto));
    final body = draft.toJson(ids);
    if (listingId != null) {
      await api.call('/listings/$listingId', method: 'PUT', body: body);
      return listingId;
    }
    final data = await api.call('/listings', method: 'POST', body: body) as Map;
    return data['id'] as String;
  }

  Future<ListingPage> mine({
    int limit = 20,
    int offset = 0,
    String? status,
  }) async {
    final response = await api.send(
      '/me/listings',
      query: {'limit': '$limit', 'offset': '$offset', 'status': ?status},
    );
    final items = [
      for (final item in response.data as List)
        Listing.fromJson(Map<String, dynamic>.from(item as Map)),
    ];
    return ListingPage(
      items,
      int.tryParse(response.header('X-Total-Count') ?? '') ??
          offset + items.length,
    );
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
