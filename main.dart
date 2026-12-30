import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

final notifications = FlutterLocalNotificationsPlugin();
final dateFormat = DateFormat('dd/MM/yyyy');
final dateTimeFormat = DateFormat('dd/MM/yyyy HH:mm');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  tzdata.initializeTimeZones();
  tz.setLocalLocation(tz.getLocation('America/Sao_Paulo'));
  const android = AndroidInitializationSettings('@mipmap/ic_launcher');
  await notifications.initialize(const InitializationSettings(android: android));
  await notifications.resolvePlatformSpecificImplementation<
      AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
  runApp(const ValidaStockApp());
}

class StockProduct {
  StockProduct({
    required this.id,
    required this.name,
    required this.quantity,
    required this.unit,
    required this.expiry,
    required this.location,
    this.lot = '',
    this.createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  final String id;
  String name;
  int quantity;
  String unit;
  DateTime expiry;
  String location; // Estoque ou Prateleira
  String lot;
  DateTime createdAt;

  Map<String, dynamic> toJson() => {
    'id': id, 'name': name, 'quantity': quantity, 'unit': unit,
    'expiry': expiry.toIso8601String(), 'location': location,
    'lot': lot, 'createdAt': createdAt.toIso8601String(),
  };

  factory StockProduct.fromJson(Map<String, dynamic> j) => StockProduct(
    id: j['id'], name: j['name'], quantity: j['quantity'],
    unit: j['unit'], expiry: DateTime.parse(j['expiry']),
    location: j['location'], lot: j['lot'] ?? '',
    createdAt: DateTime.parse(j['createdAt']),
  );
}

class Movement {
  Movement({
    required this.productName, required this.quantity, required this.unit,
    required this.from, required this.to, required this.when,
    required this.expiry, required this.lot,
  });
  final String productName;
  final int quantity;
  final String unit;
  final String from;
  final String to;
  final DateTime when;
  final DateTime expiry;
  final String lot;

  Map<String, dynamic> toJson() => {
    'productName': productName, 'quantity': quantity, 'unit': unit,
    'from': from, 'to': to, 'when': when.toIso8601String(),
    'expiry': expiry.toIso8601String(), 'lot': lot,
  };
  factory Movement.fromJson(Map<String, dynamic> j) => Movement(
    productName: j['productName'], quantity: j['quantity'], unit: j['unit'],
    from: j['from'], to: j['to'], when: DateTime.parse(j['when']),
    expiry: DateTime.parse(j['expiry']), lot: j['lot'] ?? '',
  );
}

class ValidaStockApp extends StatelessWidget {
  const ValidaStockApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'ValidaStock',
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF15966A)),
      scaffoldBackgroundColor: const Color(0xFFF7F9F7),
      appBarTheme: const AppBarTheme(backgroundColor: Colors.white),
      cardTheme: CardThemeData(color: Colors.white, elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
    ),
    home: const HomePage(),
  );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<StockProduct> products = [];
  List<Movement> movements = [];
  int tab = 0;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    final rawProducts = p.getString('products');
    final rawMovements = p.getString('movements');
    setState(() {
      products = rawProducts == null ? [] :
        (jsonDecode(rawProducts) as List).map((e) => StockProduct.fromJson(e)).toList();
      movements = rawMovements == null ? [] :
        (jsonDecode(rawMovements) as List).map((e) => Movement.fromJson(e)).toList();
      loading = false;
    });
    await scheduleAllAlerts();
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('products', jsonEncode(products.map((e) => e.toJson()).toList()));
    await p.setString('movements', jsonEncode(movements.map((e) => e.toJson()).toList()));
    await scheduleAllAlerts();
    if (mounted) setState(() {});
  }

  Future<void> scheduleAllAlerts() async {
    await notifications.cancelAll();
    var id = 1;
    for (final product in products) {
      if (product.quantity <= 0) continue;
      for (final days in [60, 30, 15, 7, 0]) {
        final date = DateTime(product.expiry.year, product.expiry.month, product.expiry.day)
            .subtract(Duration(days: days));
        final scheduled = DateTime(date.year, date.month, date.day, 9);
        if (scheduled.isAfter(DateTime.now())) {
          await notifications.zonedSchedule(
            id++, 'ValidaStock: ${product.name}',
            days == 0 ? 'Este produto vence hoje.' :
              'Faltam $days dias para o vencimento. Confira o estoque.',
            tz.TZDateTime.from(scheduled, tz.local),
            const NotificationDetails(android: AndroidNotificationDetails(
              'validade_channel', 'Alertas de validade',
              channelDescription: 'Avisos de produtos próximos do vencimento',
              importance: Importance.high, priority: Priority.high)),
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            payload: product.id,
          );
        }
      }
    }
  }

  Future<void> addProduct() async {
    final result = await Navigator.push<StockProduct>(context,
      MaterialPageRoute(builder: (_) => const ProductForm()));
    if (result != null) {
      products.add(result);
      await save();
    }
  }

  Future<void> transfer(StockProduct product) async {
    final controller = TextEditingController(text: product.quantity.toString());
    final amount = await showDialog<int>(context: context, builder: (ctx) =>
      AlertDialog(
        title: const Text('Enviar para prateleira'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(product.name),
          const SizedBox(height: 12),
          Text('Disponível: ${product.quantity} ${product.unit.toLowerCase()}(s)'),
          const SizedBox(height: 8),
          TextField(controller: controller, keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: 'Quantidade a transferir',
              border: const OutlineInputBorder(), suffixText: product.unit)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(onPressed: () {
            final n = int.tryParse(controller.text);
            if (n != null && n > 0 && n <= product.quantity) Navigator.pop(ctx, n);
          }, child: const Text('Transferir')),
        ],
      ));
    if (amount == null) return;
    final now = DateTime.now();
    movements.insert(0, Movement(productName: product.name, quantity: amount,
      unit: product.unit, from: 'Estoque', to: 'Prateleira', when: now,
      expiry: product.expiry, lot: product.lot));
    product.quantity -= amount;
    if (product.quantity == 0) {
      products.remove(product);
    }
    // O lote transferido passa a ser um item separado na prateleira.
    products.add(StockProduct(id: '${product.id}_${now.microsecondsSinceEpoch}',
      name: product.name, quantity: amount, unit: product.unit, expiry: product.expiry,
      location: 'Prateleira', lot: product.lot, createdAt: product.createdAt));
    await save();
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$amount ${product.unit.toLowerCase()}(s) enviado(s) para a prateleira.')));
  }

  int get expiring => products.where((p) => p.expiry.difference(DateTime.now()).inDays >= 0 &&
    p.expiry.difference(DateTime.now()).inDays <= 60).length;
  int get expired => products.where((p) => p.expiry.isBefore(DateTime.now())).length;

  Color statusColor(StockProduct p) {
    final days = p.expiry.difference(DateTime.now()).inDays;
    if (days < 0) return Colors.red;
    if (days <= 15) return Colors.deepOrange;
    if (days <= 60) return Colors.orange;
    return const Color(0xFF15966A);
  }

  String statusText(StockProduct p) {
    final days = p.expiry.difference(DateTime.now()).inDays;
    if (days < 0) return 'Vencido';
    if (days == 0) return 'Vence hoje';
    if (days <= 60) return 'Vence em $days dias';
    return 'Em dia';
  }

  @override
  Widget build(BuildContext context) {
    final filtered = tab == 0 ? products.where((p) => p.location == 'Estoque').toList()
      : tab == 1 ? products.where((p) => p.location == 'Prateleira').toList() : products;
    return Scaffold(
      appBar: AppBar(
        title: const Row(children: [
          Icon(Icons.inventory_2_rounded, color: Color(0xFF15966A)),
          SizedBox(width: 8), Text('ValidaStock', style: TextStyle(fontWeight: FontWeight.bold)),
        ]),
        actions: [IconButton(onPressed: () => setState(() => tab = 2),
          icon: const Icon(Icons.history), tooltip: 'Histórico')],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: addProduct, icon: const Icon(Icons.add), label: const Text('Adicionar produto')),
      body: loading ? const Center(child: CircularProgressIndicator()) :
      tab == 2 ? buildHistory() : buildInventory(filtered),
      bottomNavigationBar: NavigationBar(selectedIndex: tab,
        onDestinationSelected: (v) => setState(() => tab = v),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.warehouse_outlined), selectedIcon: Icon(Icons.warehouse), label: 'Estoque'),
          NavigationDestination(icon: Icon(Icons.shelves), selectedIcon: Icon(Icons.store), label: 'Prateleira'),
          NavigationDestination(icon: Icon(Icons.history), label: 'Histórico'),
        ]),
    );
  }

  Widget buildInventory(List<StockProduct> list) => ListView(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
    children: [
      Row(children: [
        Expanded(child: summaryCard('Produtos', '${products.length}', Icons.inventory_2_outlined, Colors.blue)),
        const SizedBox(width: 10),
        Expanded(child: summaryCard('Próximos', '$expiring', Icons.notifications_active_outlined, Colors.orange)),
        const SizedBox(width: 10),
        Expanded(child: summaryCard('Vencidos', '$expired', Icons.warning_amber_rounded, Colors.red)),
      ]),
      const SizedBox(height: 18),
      Text(tab == 0 ? 'Produtos no estoque' : 'Produtos na prateleira',
        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      if (list.isEmpty) const Card(child: Padding(padding: EdgeInsets.all(24),
        child: Center(child: Text('Nenhum produto por aqui. Toque em “Adicionar produto”.')))),
      ...list.map((p) => Card(
        margin: const EdgeInsets.only(bottom: 10),
        child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(p.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
            Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(color: statusColor(p).withOpacity(.12), borderRadius: BorderRadius.circular(20)),
              child: Text(statusText(p), style: TextStyle(color: statusColor(p), fontSize: 11, fontWeight: FontWeight.bold))),
          ]),
          const SizedBox(height: 7),
          Text('${p.quantity} ${p.unit}(s)  •  Validade: ${dateFormat.format(p.expiry)}',
            style: const TextStyle(color: Colors.black54)),
          if (p.lot.isNotEmpty) Text('Lote: ${p.lot}', style: const TextStyle(color: Colors.black54)),
          const SizedBox(height: 8),
          Row(children: [
            Icon(Icons.location_on_outlined, size: 16, color: Colors.grey.shade600),
            Text(p.location, style: TextStyle(color: Colors.grey.shade700)),
            const Spacer(),
            if (p.location == 'Estoque')
              TextButton.icon(onPressed: () => transfer(p),
                icon: const Icon(Icons.move_to_inbox_outlined), label: const Text('Enviar para prateleira')),
          ]),
        ])),
      )),
    ],
  );

  Widget summaryCard(String label, String value, IconData icon, Color color) => Card(
    child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, color: color, size: 20), const SizedBox(height: 8),
      Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
      Text(label, style: const TextStyle(fontSize: 11, color: Colors.black54)),
    ])),
  );

  Widget buildHistory() => ListView(padding: const EdgeInsets.all(16), children: [
    const Text('Histórico de movimentações', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
    const SizedBox(height: 10),
    if (movements.isEmpty) const Card(child: Padding(padding: EdgeInsets.all(24),
      child: Center(child: Text('As transferências aparecerão aqui.')))),
    ...movements.map((m) => Card(child: ListTile(
      leading: const CircleAvatar(backgroundColor: Color(0xFFE4F5EC),
        child: Icon(Icons.move_to_inbox, color: Color(0xFF15966A))),
      title: Text(m.productName, style: const TextStyle(fontWeight: FontWeight.bold)),
      subtitle: Text('${m.quantity} ${m.unit}(s) • ${m.from} → ${m.to}\n'
        'Enviado em ${dateTimeFormat.format(m.when)}\nValidade: ${dateFormat.format(m.expiry)}'
        '${m.lot.isEmpty ? '' : '\nLote: ${m.lot}'}'),
      isThreeLine: true,
    ))),
  ]);
}

class ProductForm extends StatefulWidget {
  const ProductForm({super.key});
  @override
  State<ProductForm> createState() => _ProductFormState();
}

class _ProductFormState extends State<ProductForm> {
  final name = TextEditingController();
  final quantity = TextEditingController(text: '1');
  final lot = TextEditingController();
  String unit = 'Unidade';
  DateTime? expiry;

  @override
  void dispose() {
    name.dispose(); quantity.dispose(); lot.dispose(); super.dispose();
  }

  Future<void> pickDate() async {
    final picked = await showDatePicker(context: context,
      initialDate: DateTime.now().add(const Duration(days: 90)),
      firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 3650)),
      helpText: 'Selecione a validade');
    if (picked != null) setState(() => expiry = picked);
  }

  void submit() {
    final q = int.tryParse(quantity.text);
    if (name.text.trim().isEmpty || q == null || q <= 0 || expiry == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Preencha nome, quantidade e validade corretamente.')));
      return;
    }
    Navigator.pop(context, StockProduct(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: name.text.trim(), quantity: q, unit: unit, expiry: expiry!,
      location: 'Estoque', lot: lot.text.trim()));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Adicionar produto')),
    body: ListView(padding: const EdgeInsets.all(18), children: [
      TextField(controller: name, decoration: const InputDecoration(
        labelText: 'Nome do produto', prefixIcon: Icon(Icons.inventory_2_outlined),
        border: OutlineInputBorder())),
      const SizedBox(height: 14),
      TextField(controller: quantity, keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: 'Quantidade',
          prefixIcon: Icon(Icons.numbers), border: OutlineInputBorder())),
      const SizedBox(height: 14),
      const Text('Tipo de quantidade', style: TextStyle(fontWeight: FontWeight.w600)),
      const SizedBox(height: 7),
      SegmentedButton<String>(segments: const [
        ButtonSegment(value: 'Unidade', label: Text('Unidade'), icon: Icon(Icons.widgets_outlined)),
        ButtonSegment(value: 'Caixa', label: Text('Caixa'), icon: Icon(Icons.inventory_2_outlined)),
      ], selected: {unit}, onSelectionChanged: (s) => setState(() => unit = s.first)),
      const SizedBox(height: 14),
      TextField(controller: lot, decoration: const InputDecoration(
        labelText: 'Lote (opcional)', prefixIcon: Icon(Icons.qr_code_2),
        border: OutlineInputBorder())),
      const SizedBox(height: 14),
      OutlinedButton.icon(onPressed: pickDate,
        icon: const Icon(Icons.calendar_month),
        label: Text(expiry == null ? 'Selecionar data de validade' : 'Validade: ${dateFormat.format(expiry!)}'),
        style: OutlinedButton.styleFrom(padding: const EdgeInsets.all(16))),
      const SizedBox(height: 22),
      FilledButton.icon(onPressed: submit, icon: const Icon(Icons.save),
        label: const Text('Salvar no estoque'),
        style: FilledButton.styleFrom(padding: const EdgeInsets.all(16))),
      const SizedBox(height: 10),
      const Text('O produto será cadastrado inicialmente no estoque. Você poderá transferir qualquer quantidade para a prateleira depois.',
        textAlign: TextAlign.center, style: TextStyle(color: Colors.black54)),
    ]),
  );
}
