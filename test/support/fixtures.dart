import 'dart:convert';

import 'package:http/http.dart' as http;

/// A listing in the ListingWithSeller shape returned by GET /listings.
Map<String, dynamic> listingJson(String id) => {
  'id': id,
  'seller_id': 'seller-1',
  'seller_name': 'Ana Quispe',
  'title': 'Título $id',
  'description': 'Descripción de prueba',
  'price': 10,
  'campus': 'Monterrico',
  'category': 'Libros',
  'condition': 'Usado',
  'image_id': 'img-$id',
  'status': 'available',
  'created_at': '2026-10-19T10:00:00Z',
  'reserved_deal_id': null,
  'type': 'product',
  'continuous': false,
  'favorited_at': '2026-10-19T11:00:00Z',
};

const profileJson = <String, dynamic>{
  'id': 'user-1',
  'email': 'ana@upc.edu.pe',
  'name': 'Ana Quispe',
  'campus': 'Monterrico',
  'career': 'Ingeniería de Sistemas',
  'cycle': '5',
  'language': 'es',
  'payment_phone': null,
};

const metaJson = <String, dynamic>{
  'campuses': ['Monterrico', 'San Miguel', 'San Isidro', 'Villa'],
  'categories': ['Tecnología', 'Libros', 'Ropa', 'Otros'],
  'conditions': ['Nuevo', 'Como nuevo', 'Usado'],
  'types': ['product', 'service', 'tutoring'],
  'suggested_meeting_points': {
    'Monterrico': ['Biblioteca'],
  },
};

http.Response jsonResponse(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status);

/// What the signed-in shell reads on its own, so app-level tests only describe
/// the requests they care about.
http.Response shellResponse(http.Request request) => switch (request.url.path) {
  '/api/auth/me' => jsonResponse(profileJson),
  '/api/meta' => jsonResponse(metaJson),
  '/api/me/summary' => jsonResponse({
    'unread_notifications': 0,
    'unread_conversations': 0,
    'unread_messages': 0,
  }),
  _ => jsonResponse(const <Object>[]),
};
