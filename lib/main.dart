import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:image_picker/image_picker.dart';

import 'api.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const UpcxApp());
}

const upcxPrimary = Color(0xffa6192e);
const upcxPrimaryDark = Color(0xff7c1022);
const upcxRose = Color(0xfff9ecee);

class UpcxApp extends StatelessWidget {
  const UpcxApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'UPC-X',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: upcxPrimary).copyWith(
        primary: upcxPrimary,
        onPrimary: Colors.white,
        primaryContainer: upcxRose,
        onPrimaryContainer: upcxPrimaryDark,
        secondary: upcxPrimaryDark,
        onSecondary: Colors.white,
        secondaryContainer: const Color(0xffecebe8),
        onSecondaryContainer: const Color(0xff1c1b1a),
        tertiary: const Color(0xff0b6b5b),
        onTertiary: Colors.white,
        tertiaryContainer: const Color(0xffe8f3ef),
        onTertiaryContainer: const Color(0xff0b6b5b),
        error: upcxPrimaryDark,
        onError: Colors.white,
        errorContainer: upcxRose,
        onErrorContainer: upcxPrimaryDark,
        surface: Colors.white,
        onSurface: const Color(0xff1c1b1a),
        onSurfaceVariant: const Color(0xff68635f),
        surfaceTint: Colors.transparent,
        surfaceContainerLowest: Colors.white,
        surfaceContainerLow: const Color(0xfffaf9f7),
        surfaceContainer: const Color(0xfff0efec),
        surfaceContainerHigh: const Color(0xffecebe8),
        surfaceContainerHighest: const Color(0xffe4e2dd),
        outline: const Color(0xff68635f),
        outlineVariant: const Color(0xffe4e2dd),
        inversePrimary: const Color(0xfff2c7cd),
      ),
      scaffoldBackgroundColor: const Color(0xfff6f5f3),
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(),
        filled: true,
        fillColor: Colors.white,
      ),
    ),
    home: const MarketplaceScreen(),
  );
}

class MarketplaceScreen extends StatefulWidget {
  const MarketplaceScreen({super.key});
  @override
  State<MarketplaceScreen> createState() => _MarketplaceScreenState();
}

class _MarketplaceScreenState extends State<MarketplaceScreen> {
  final api = UpcxApi();
  final storage = const FlutterSecureStorage();
  final fields = <String, TextEditingController>{};
  final authKey = GlobalKey<FormState>();
  final publishKey = GlobalKey<FormState>();
  final dealKey = GlobalKey<FormState>();
  Map<String, dynamic>? me, current, selected;
  List<dynamic> listings = [], threads = [];
  bool busy = false, preview = false;
  int page = 0, rating = 5;
  String mode = 'login',
      challenge = '',
      imageId = '',
      campus = 'Monterrico',
      category = 'Tecnología',
      condition = 'Usado',
      filterCampus = '',
      filterCategory = '',
      notice = '';
  DateTime? meetingAt;
  Timer? timer;
  final campuses = ['Monterrico', 'San Miguel', 'San Isidro', 'Villa'];
  final categories = ['Tecnología', 'Libros', 'Ropa', 'Otros'];
  TextEditingController ctl(String key) =>
      fields.putIfAbsent(key, () => TextEditingController());
  String value(String key) => ctl(key).text.trim();
  @override
  void initState() {
    super.initState();
    unawaited(restore());
    timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (me != null && page == 2 && !busy) {
        unawaited(poll());
      }
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    api.close();
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> restore() async {
    await run(() async {
      api.token = await storage.read(key: 'session');
      if (api.token != null) {
        try {
          me = Map<String, dynamic>.from(await api.call('/auth/me'));
          await refresh();
        } on ApiException catch (e) {
          if (e.status != 401) {
            rethrow;
          }
          await storage.delete(key: 'session');
          api.token = null;
        }
      }
    });
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) {
      return;
    }
    setState(() {
      busy = true;
      notice = '';
    });
    try {
      await action();
    } catch (e) {
      if (mounted) {
        setState(
          () => notice = e is ApiException ? e.message : 'No se pudo completar. Revisa la conexión e inténtalo otra vez.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  Future<void> refresh() async {
    listings = await api.call(
      '/listings?q=${Uri.encodeComponent(value('search'))}&campus=${Uri.encodeComponent(filterCampus)}&category=${Uri.encodeComponent(filterCategory)}',
    );
    threads = await api.call('/conversations');
  }

  Future<void> poll() async {
    try {
      final next = await api.call('/conversations');
      final id = current?['id'];
      final detail = id == null ? null : await api.call('/conversations/$id');
      if (mounted && me != null && page == 2) {
        setState(() {
          threads = next;
          if (current?['id'] == id) {
            current = detail;
          }
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => notice =
              'No se pudo actualizar. Pulsa Actualizar para reintentar.',
        );
      }
    }
  }

  Future<void> authenticate() async {
    if (!authKey.currentState!.validate()) {
      return;
    }
    await run(() async {
      if (mode == 'login') {
        final result = await api.call(
          '/auth/login',
          method: 'POST',
          body: {'email': value('email'), 'password': ctl('password').text},
        );
        api.token = result['token'];
        await storage.write(key: 'session', value: api.token);
        ctl('password').clear();
        me = Map<String, dynamic>.from(await api.call('/auth/me'));
        await refresh();
      } else if (['register', 'forgot', 'resend'].contains(mode)) {
        final r = await api.call(
          '/auth/$mode',
          method: 'POST',
          body: {
            'email': value('email'),
            'password': ctl('password').text,
            'name': value('name'),
          },
        );
        challenge = r['challengeId'];
        mode = mode == 'forgot' ? 'reset' : 'verify';
        ctl('code').clear();
        ctl('password').clear();
        notice = 'Revisa tu correo e ingresa el código.';
      } else {
        await api.call(
          '/auth/$mode',
          method: 'POST',
          body: {
            'challengeId': challenge,
            'code': value('code'),
            'password': ctl('password').text,
          },
        );
        mode = 'login';
        ctl('password').clear();
        notice = 'Acceso actualizado. Ya puedes ingresar.';
      }
    });
  }

  Future<void> openThread(String id) async {
    current = Map<String, dynamic>.from(await api.call('/conversations/$id'));
    ctl('agreedPrice').text = current!['price'].toString();
    ctl('message').clear();
    selected = null;
    page = 2;
  }

  Future<void> contact(Map<String, dynamic> item) => run(() async {
    final c = await api.call(
      '/listings/${item['id']}/contact',
      method: 'POST',
      body: {},
    );
    await openThread(c['id']);
    await refresh();
  });
  Future<void> send() => run(() async {
    current = await api.call(
      '/conversations/${current!['id']}/messages',
      method: 'POST',
      body: {'content': value('message')},
    );
    ctl('message').clear();
  });
  Future<void> transition(String action) async {
    if (action == 'cancel' &&
        !await confirm(
          '¿Cancelar el acuerdo?',
          'Se liberará la reserva y ambos verán la cancelación.',
        )) {
      return;
    }
    await run(() async {
      current = await api.call(
        '/conversations/${current!['id']}/deal/$action',
        method: 'POST',
        body: {},
      );
      await refresh();
    });
  }

  Future<bool> confirm(String title, String body) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Volver'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Confirmar'),
            ),
          ],
        ),
      ) ??
      false;
  Future<void> logout() async {
    if (!await confirm(
      '¿Cerrar sesión?',
      'Podrás volver con tu correo y contraseña.',
    )) {
      return;
    }
    await run(() async {
      await api.call('/auth/logout', method: 'POST', body: {});
      await storage.delete(key: 'session');
      api.token = null;
      me = null;
      current = null;
      selected = null;
      threads = [];
      listings = [];
      mode = 'login';
      page = 0;
    });
  }

  Widget field(
    String key,
    String label, {
    bool secret = false,
    bool required = true,
    int max = 200,
    TextInputType? keyboard,
    int lines = 1,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextFormField(
      controller: ctl(key),
      decoration: InputDecoration(labelText: label),
      obscureText: secret,
      maxLength: max,
      maxLines: lines,
      keyboardType: keyboard,
      enabled: !busy,
      validator: (v) {
        if (required && (v == null || v.trim().isEmpty)) {
          return 'Completa este campo.';
        }
        if (key == 'email' &&
            !RegExp(
              r'^[^@\s]+@upc\.edu\.pe$',
              caseSensitive: false,
            ).hasMatch(v ?? '')) {
          return 'Usa tu correo @upc.edu.pe.';
        }
        if (key == 'password' && mode != 'login' && (v?.length ?? 0) < 12) {
          return 'Usa al menos 12 caracteres.';
        }
        if (key == 'code' && !RegExp(r'^\d{6}$').hasMatch(v ?? '')) {
          return 'Ingresa los seis dígitos.';
        }
        if ((key == 'price' || key == 'agreedPrice') &&
            (double.tryParse(v ?? '') ?? 0) <= 0) {
          return 'Ingresa un precio mayor que cero.';
        }
        return null;
      },
    ),
  );
  Widget select(
    String label,
    String selected,
    List<String> options,
    void Function(String) change,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: DropdownButtonFormField<String>(
      key: ValueKey('$label-$selected'),
      initialValue: selected,
      decoration: InputDecoration(labelText: label),
      items: options
          .map(
            (v) => DropdownMenuItem(
              value: v,
              child: Text(v.isEmpty ? 'Todos' : v),
            ),
          )
          .toList(),
      onChanged: busy ? null : (v) => setState(() => change(v!)),
    ),
  );
  Widget button(String label, VoidCallback action, {bool disabled = false}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: FilledButton(
          onPressed: busy || disabled ? null : action,
          child: Text(label),
        ),
      );
  Widget title(String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 16),
    child: Text(text, style: Theme.of(context).textTheme.headlineSmall),
  );
  Widget photo(String id, {double height = 190}) => Image.network(
    api.image(id),
    height: height,
    width: double.infinity,
    fit: BoxFit.cover,
    errorBuilder: (_, e, stack) => const SizedBox(
      height: 100,
      child: Center(child: Text('No se pudo cargar la imagen.')),
    ),
  );
  String label(dynamic status) =>
      {
        'available': 'Disponible',
        'reserved': 'Reservado',
        'sold': 'Vendido',
        'proposed': 'Esperando aceptación',
        'agreed': 'Encuentro acordado',
        'completed': 'Entrega completada',
        'cancelled': 'Cancelado',
      }[status] ??
      '$status';
  Widget authView() => Form(
    key: authKey,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: upcxPrimaryDark,
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'DE ESTUDIANTE A ESTUDIANTE',
                style: TextStyle(color: Colors.white70),
              ),
              SizedBox(height: 12),
              Text(
                'Lo que necesitas.\nMás cerca de ti.',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 30,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
        title(
          mode == 'login'
              ? 'Ingresa a UPC-X'
              : mode == 'register'
              ? 'Crea tu cuenta'
              : mode == 'verify'
              ? 'Verifica tu correo'
              : 'Recupera tu acceso',
        ),
        if (mode == 'register') field('name', 'Tu nombre', max: 80),
        if (!['verify', 'reset'].contains(mode))
          field(
            'email',
            'Correo institucional',
            max: 254,
            keyboard: TextInputType.emailAddress,
          ),
        if (['verify', 'reset'].contains(mode))
          field(
            'code',
            'Código de verificación',
            max: 6,
            keyboard: TextInputType.number,
          ),
        if (['login', 'register', 'reset'].contains(mode))
          field('password', 'Contraseña', secret: true, max: 72),
        button(mode == 'login' ? 'Ingresar' : 'Continuar', authenticate),
        Wrap(
          children: [
            for (final entry in {
              'login': 'Iniciar sesión',
              'register': 'Crear cuenta',
              'forgot': 'Olvidé mi contraseña',
              'resend': 'Reenviar verificación',
            }.entries)
              TextButton(
                onPressed: busy
                    ? null
                    : () => setState(() {
                        mode = entry.key;
                        notice = '';
                      }),
                child: Text(entry.value),
              ),
          ],
        ),
      ],
    ),
  );
  Widget catalog() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      title('Un buen hallazgo empieza aquí.'),
      const Text('Compra y vende entre estudiantes UPC.'),
      const SizedBox(height: 20),
      field('search', 'Buscar avisos', required: false),
      select('Campus', filterCampus, [
        '',
        ...campuses,
      ], (v) => filterCampus = v),
      select('Categoría', filterCategory, [
        '',
        ...categories,
      ], (v) => filterCategory = v),
      button('Buscar / Actualizar', () => run(refresh)),
      if (selected != null)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                photo(selected!['image_id']),
                title(selected!['title']),
                Text(selected!['description']),
                Text('S/ ${selected!['price']} · ${selected!['campus']}'),
                Text('Publicado por ${selected!['seller_name']}'),
                Text(label(selected!['status'])),
                if (selected!['seller_id'] != me!['id'])
                  button(
                    'Contactar vendedor',
                    () => contact(selected!),
                    disabled: selected!['status'] != 'available',
                  ),
                TextButton(
                  onPressed: () => setState(() => selected = null),
                  child: const Text('Volver a los avisos'),
                ),
              ],
            ),
          ),
        ),
      if (listings.isEmpty)
        const Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Aún no hay avisos. Prueba otros filtros o publica el primero.',
          ),
        ),
      for (final item in listings)
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              photo(item['image_id']),
              Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item['title'],
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Text('S/ ${item['price']} · ${item['campus']}'),
                    Text(label(item['status'])),
                    button(
                      'Ver aviso',
                      () => setState(
                        () => selected = Map<String, dynamic>.from(item),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
    ],
  );
  Widget publishView() => Form(
    key: publishKey,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        title(preview ? 'Revisa tu aviso' : 'Publica tu aviso'),
        if (!preview) ...[
          field('title', 'Título', max: 100),
          field('description', 'Descripción', max: 2000, lines: 4),
          field(
            'price',
            'Precio en soles',
            keyboard: const TextInputType.numberWithOptions(decimal: true),
          ),
          select('Campus', campus, campuses, (v) => campus = v),
          select('Categoría', category, categories, (v) => category = v),
          select('Condición', condition, [
            'Usado',
            'Nuevo',
          ], (v) => condition = v),
          button(
            'Elegir foto (JPEG o PNG, hasta 5 MB)',
            () => run(() async {
              final file = await ImagePicker().pickImage(
                source: ImageSource.gallery,
                maxWidth: 2400,
                imageQuality: 85,
              );
              if (file != null) {
                imageId = await api.upload(file.path);
              }
            }),
          ),
          if (imageId.isNotEmpty) photo(imageId),
          button('Revisar aviso', () {
            if (publishKey.currentState!.validate()) {
              setState(() => preview = true);
            }
          }, disabled: imageId.isEmpty),
        ] else ...[
          photo(imageId),
          title(value('title')),
          Text(value('description')),
          Text('S/ ${value('price')} · $campus · $condition'),
          button('Editar', () => setState(() => preview = false)),
          button(
            'Confirmar publicación',
            () => run(() async {
              await api.call(
                '/listings',
                method: 'POST',
                body: {
                  'title': value('title'),
                  'description': value('description'),
                  'price': double.parse(value('price')),
                  'campus': campus,
                  'category': category,
                  'condition': condition,
                  'imageId': imageId,
                },
              );
              preview = false;
              imageId = '';
              ctl('title').clear();
              ctl('description').clear();
              page = 0;
              await refresh();
              notice = 'Tu aviso ya está publicado.';
            }),
          ),
        ],
      ],
    ),
  );
  Future<void> chooseTime() async {
    final day = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(const Duration(days: 1)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (day == null || !mounted) {
      return;
    }
    final time = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 12, minute: 0),
    );
    if (time != null && mounted) {
      setState(
        () => meetingAt = DateTime(
          day.year,
          day.month,
          day.day,
          time.hour,
          time.minute,
        ),
      );
    }
  }

  Widget messagesView() {
    final c = current;
    final d = c?['deal'];
    final buyer = c?['buyer_id'] == me?['id'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        title('Tus conversaciones'),
        button('Actualizar', () => run(poll)),
        for (final t in threads)
          Card(
            child: ListTile(
              title: Text(t['title']),
              subtitle: Text('${t['buyer_name']} · ${t['seller_name']}'),
              onTap: busy ? null : () => run(() => openThread(t['id'])),
            ),
          ),
        if (threads.isEmpty) const Text('Contacta un aviso para comenzar.'),
        if (c != null) ...[
          title(c['title']),
          Text('${c['buyer_name']} y ${c['seller_name']} · ${c['campus']}'),
          for (final m in c['messages'])
            Align(
              alignment: m['sender_id'] == me!['id']
                  ? Alignment.centerRight
                  : Alignment.centerLeft,
              child: Container(
                margin: const EdgeInsets.symmetric(vertical: 6),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: m['sender_id'] == me!['id']
                      ? const Color(0xfff9ecee)
                      : Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  '${m['sender_id'] == me!['id'] ? 'Tú' : 'Tu contraparte'}: ${m['content']}',
                ),
              ),
            ),
          field('message', 'Mensaje', required: false, max: 2000, lines: 2),
          button('Enviar', () => value('message').isNotEmpty ? send() : null),
          title('Acuerdo de encuentro'),
          const Text(
            'El pago se acuerda directamente. UPC-X no procesa ni verifica pagos.',
          ),
          if (d == null)
            Form(
              key: dealKey,
              child: Column(
                children: [
                  field(
                    'agreedPrice',
                    'Precio acordado en soles',
                    keyboard: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                  ),
                  field('point', 'Punto de encuentro en ${c['campus']}'),
                  button(
                    meetingAt == null
                        ? 'Elegir fecha y hora'
                        : meetingAt.toString(),
                    chooseTime,
                  ),
                  button(
                    'Proponer encuentro',
                    () => run(() async {
                      if (!dealKey.currentState!.validate()) {
                        return;
                      }
                      current = await api.call(
                        '/conversations/${c['id']}/deal',
                        method: 'POST',
                        body: {
                          'price': double.parse(value('agreedPrice')),
                          'campus': c['campus'],
                          'meetingPoint': value('point'),
                          'meetingAt': meetingAt!.toUtc().toIso8601String(),
                        },
                      );
                    }),
                    disabled: meetingAt == null,
                  ),
                ],
              ),
            )
          else ...[
            title(label(d['status'])),
            Text(
              'S/ ${d['price']} · ${d['campus']}\n${d['meeting_point']}\n${DateTime.parse(d['meeting_at']).toLocal()}',
            ),
            Text(
              'Comprador: ${d['buyer_confirmed']
                  ? 'entrega confirmada'
                  : d['buyer_accepted']
                  ? 'encuentro aceptado'
                  : 'pendiente'}\nVendedor: ${d['seller_confirmed']
                  ? 'entrega confirmada'
                  : d['seller_accepted']
                  ? 'encuentro aceptado'
                  : 'pendiente'}',
            ),
            if (d['status'] == 'proposed' &&
                !(buyer ? d['buyer_accepted'] : d['seller_accepted']))
              button('Aceptar encuentro', () => transition('accept')),
            if (d['status'] == 'agreed' &&
                !(buyer ? d['buyer_confirmed'] : d['seller_confirmed']))
              button(
                buyer
                    ? 'Confirmo que recibí el producto'
                    : 'Confirmo que entregué el producto',
                () => transition('confirm'),
              ),
            if (['proposed', 'agreed'].contains(d['status']))
              button('Cancelar acuerdo', () => transition('cancel')),
            if (d['status'] == 'completed' &&
                !(c['reviews'] as List).any(
                  (r) => r['reviewer_id'] == me!['id'],
                )) ...[
              title('¿Cómo fue la entrega?'),
              select('Calificación', '$rating', [
                '5',
                '4',
                '3',
                '2',
                '1',
              ], (v) => rating = int.parse(v)),
              field('review', 'Tu reseña', max: 1000, lines: 3),
              button(
                'Publicar reseña',
                () => run(() async {
                  current = await api.call(
                    '/conversations/${c['id']}/reviews',
                    method: 'POST',
                    body: {'rating': rating, 'comment': value('review')},
                  );
                  ctl('review').clear();
                }),
              ),
            ],
            for (final r in c['reviews'])
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text('${r['rating']}/5 · ${r['comment']}'),
              ),
          ],
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('UPC-X'),
      actions: [
        if (me != null)
          IconButton(
            onPressed: busy ? null : logout,
            icon: const Icon(Icons.logout),
            tooltip: 'Cerrar sesión',
          ),
      ],
    ),
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (busy) const LinearProgressIndicator(),
            if (notice.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(notice, style: const TextStyle(color: upcxPrimary)),
              ),
            me == null
                ? authView()
                : page == 0
                ? catalog()
                : page == 1
                ? publishView()
                : messagesView(),
          ],
        ),
      ),
    ),
    bottomNavigationBar: me == null
        ? null
        : NavigationBar(
            selectedIndex: page,
            onDestinationSelected: (v) {
              setState(() => page = v);
              unawaited(run(refresh));
            },
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.search),
                label: 'Explorar',
              ),
              NavigationDestination(
                icon: Icon(Icons.add_circle_outline),
                label: 'Publicar',
              ),
              NavigationDestination(
                icon: Icon(Icons.chat_bubble_outline),
                label: 'Conversaciones',
              ),
            ],
          ),
  );
}
