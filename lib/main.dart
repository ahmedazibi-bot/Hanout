import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:io';
import 'package:path/path.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Intl.defaultLocale = 'ar';
  runApp(const SevenAnoutApp());
}

class SevenAnoutApp extends StatelessWidget {
  const SevenAnoutApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '7anout',
      theme: ThemeData(
        useMaterial3: true,
        primaryColor: const Color(0xFF2E7D32),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2E7D32),
        ),
      ),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('ar', ''), Locale('en', '')],
      locale: const Locale('ar', ''),
      home: const DashboardScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}

// ==================== DATABASE HELPER ====================
class DatabaseHelper {
  static final DatabaseHelper _instance = DatabaseHelper._internal();
  static Database? _database;

  factory DatabaseHelper() {
    return _instance;
  }

  DatabaseHelper._internal();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    String path = join(
      (await getApplicationDocumentsDirectory()).path,
      'seven_anout.db',
    );

    return await openDatabase(
      path,
      version: 1,
      onCreate: _createTables,
    );
  }

  Future<void> _createTables(Database db, int version) async {
    // Create Products Table
    await db.execute('''
      CREATE TABLE products (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        barcode TEXT UNIQUE NOT NULL,
        selling_price REAL NOT NULL DEFAULT 0.0,
        stock_quantity REAL NOT NULL DEFAULT 0.0,
        created_at TEXT DEFAULT CURRENT_TIMESTAMP
      )
    ''');

    // Create Purchases Table
    await db.execute('''
      CREATE TABLE purchases (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        total_amount REAL NOT NULL DEFAULT 0.0,
        description TEXT,
        date TEXT DEFAULT CURRENT_TIMESTAMP
      )
    ''');

    // Create Sales Table
    await db.execute('''
      CREATE TABLE sales (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        product_id INTEGER NOT NULL,
        quantity REAL NOT NULL,
        total_price REAL NOT NULL,
        date TEXT DEFAULT CURRENT_TIMESTAMP,
        FOREIGN KEY (product_id) REFERENCES products (id) ON DELETE CASCADE
      )
    ''');

    // Create Purchase Items Table
    await db.execute('''
      CREATE TABLE purchase_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        purchase_id INTEGER NOT NULL,
        product_id INTEGER NOT NULL,
        quantity REAL NOT NULL,
        unit_price REAL NOT NULL,
        FOREIGN KEY (purchase_id) REFERENCES purchases (id) ON DELETE CASCADE,
        FOREIGN KEY (product_id) REFERENCES products (id) ON DELETE CASCADE
      )
    ''');

    // Insert Sample Data
    await _insertSampleData(db);
  }

  Future<void> _insertSampleData(Database db) async {
    final products = [
      {'name': 'الحليب', 'barcode': '001', 'selling_price': 150.0, 'stock_quantity': 50.0},
      {'name': 'الخبز', 'barcode': '002', 'selling_price': 50.0, 'stock_quantity': 100.0},
      {'name': 'الزيت', 'barcode': '003', 'selling_price': 500.0, 'stock_quantity': 20.0},
      {'name': 'السكر', 'barcode': '004', 'selling_price': 200.0, 'stock_quantity': 30.0},
      {'name': 'القهوة', 'barcode': '005', 'selling_price': 800.0, 'stock_quantity': 15.0},
    ];

    for (var product in products) {
      await db.insert('products', product);
    }
  }

  // ===== PRODUCTS OPERATIONS =====
  Future<List<Map<String, dynamic>>> getProducts() async {
    final db = await database;
    return await db.query('products');
  }

  Future<int> insertProduct(String name, String barcode, double price, double quantity) async {
    final db = await database;
    return await db.insert('products', {
      'name': name,
      'barcode': barcode,
      'selling_price': price,
      'stock_quantity': quantity,
    });
  }

  Future<int> updateProduct(int id, String name, String barcode, double price, double quantity) async {
    final db = await database;
    return await db.update(
      'products',
      {
        'name': name,
        'barcode': barcode,
        'selling_price': price,
        'stock_quantity': quantity,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteProduct(int id) async {
    final db = await database;
    return await db.delete('products', where: 'id = ?', whereArgs: [id]);
  }

  Future<Map<String, dynamic>?> getProductByBarcode(String barcode) async {
    final db = await database;
    final result = await db.query('products', where: 'barcode = ?', whereArgs: [barcode]);
    return result.isNotEmpty ? result.first : null;
  }

  // ===== SALES OPERATIONS =====
  Future<int> insertSale(int productId, double quantity, double totalPrice) async {
    final db = await database;
    int saleId = await db.insert('sales', {
      'product_id': productId,
      'quantity': quantity,
      'total_price': totalPrice,
      'date': DateTime.now().toString(),
    });

    // Update stock
    await _updateStockAfterSale(productId, quantity);
    return saleId;
  }

  Future<void> _updateStockAfterSale(int productId, double quantity) async {
    final db = await database;
    final product = await db.query('products', where: 'id = ?', whereArgs: [productId]);
    if (product.isNotEmpty) {
      double currentStock = product.first['stock_quantity'] as double;
      await db.update(
        'products',
        {'stock_quantity': currentStock - quantity},
        where: 'id = ?',
        whereArgs: [productId],
      );
    }
  }

  Future<List<Map<String, dynamic>>> getSalesByDate(String date) async {
    final db = await database;
    return await db.query(
      'sales',
      where: 'DATE(date) = ?',
      whereArgs: [date],
    );
  }

  Future<List<Map<String, dynamic>>> getAllSales() async {
    final db = await database;
    return await db.query('sales');
  }

  // ===== PURCHASES OPERATIONS =====
  Future<int> insertPurchase(String description, double totalAmount, List<Map<String, dynamic>> items) async {
    final db = await database;
    int purchaseId = await db.insert('purchases', {
      'description': description,
      'total_amount': totalAmount,
      'date': DateTime.now().toString(),
    });

    for (var item in items) {
      await db.insert('purchase_items', {
        'purchase_id': purchaseId,
        'product_id': item['product_id'],
        'quantity': item['quantity'],
        'unit_price': item['unit_price'],
      });

      // Update stock
      await _updateStockAfterPurchase(item['product_id'], item['quantity']);
    }

    return purchaseId;
  }

  Future<void> _updateStockAfterPurchase(int productId, double quantity) async {
    final db = await database;
    final product = await db.query('products', where: 'id = ?', whereArgs: [productId]);
    if (product.isNotEmpty) {
      double currentStock = product.first['stock_quantity'] as double;
      await db.update(
        'products',
        {'stock_quantity': currentStock + quantity},
        where: 'id = ?',
        whereArgs: [productId],
      );
    }
  }

  Future<List<Map<String, dynamic>>> getPurchasesByDate(String date) async {
    final db = await database;
    return await db.query(
      'purchases',
      where: 'DATE(date) = ?',
      whereArgs: [date],
      orderBy: 'date DESC',
      limit: 10,
    );
  }

  Future<List<Map<String, dynamic>>> getLatestPurchases() async {
    final db = await database;
    return await db.query(
      'purchases',
      orderBy: 'date DESC',
      limit: 10,
    );
  }

  Future<List<Map<String, dynamic>>> getPurchaseItems(int purchaseId) async {
    final db = await database;
    return await db.rawQuery('''
      SELECT pi.*, p.name FROM purchase_items pi
      JOIN products p ON pi.product_id = p.id
      WHERE pi.purchase_id = ?
    ''', [purchaseId]);
  }
}

// ==================== FINANCIAL ENGINE ====================
class FinancialEngine {
  final DatabaseHelper dbHelper;

  FinancialEngine(this.dbHelper);

  Future<double> getDailySalesTotal(String date) async {
    final sales = await dbHelper.getSalesByDate(date);
    double total = 0;
    for (var sale in sales) {
      total += (sale['total_price'] as double);
    }
    return total;
  }

  Future<double> getDailyPurchasesTotal(String date) async {
    final purchases = await dbHelper.getPurchasesByDate(date);
    double total = 0;
    for (var purchase in purchases) {
      total += (purchase['total_amount'] as double);
    }
    return total;
  }

  Future<double> getDailyProfit(String date) async {
    double sales = await getDailySalesTotal(date);
    double purchases = await getDailyPurchasesTotal(date);
    return sales - purchases;
  }

  Future<double> getTotalSales() async {
    final sales = await dbHelper.getAllSales();
    double total = 0;
    for (var sale in sales) {
      total += (sale['total_price'] as double);
    }
    return total;
  }

  Future<double> getTotalPurchases() async {
    final db = await dbHelper.database;
    final result = await db.rawQuery('SELECT SUM(total_amount) as total FROM purchases');
    return (result.first['total'] as double?) ?? 0.0;
  }

  Future<double> getTotalProfit() async {
    double sales = await getTotalSales();
    double purchases = await getTotalPurchases();
    return sales - purchases;
  }
}

// ==================== DASHBOARD SCREEN ====================
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({Key? key}) : super(key: key);

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final dbHelper = DatabaseHelper();
  late FinancialEngine financialEngine;
  late DateTime selectedDate;
  double dailySales = 0;
  double dailyPurchases = 0;
  double dailyProfit = 0;
  double totalSales = 0;
  double totalPurchases = 0;
  double totalProfit = 0;
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    financialEngine = FinancialEngine(dbHelper);
    selectedDate = DateTime.now();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => isLoading = true);
    String dateStr = '${selectedDate.year}-${selectedDate.month.toString().padLeft(2, '0')}-${selectedDate.day.toString().padLeft(2, '0')}';
    
    final daily = await financialEngine.getDailySalesTotal(dateStr);
    final purchases = await financialEngine.getDailyPurchasesTotal(dateStr);
    final profit = await financialEngine.getDailyProfit(dateStr);
    final total = await financialEngine.getTotalSales();
    final totalPurch = await financialEngine.getTotalPurchases();
    final totalProf = await financialEngine.getTotalProfit();

    setState(() {
      dailySales = daily;
      dailyPurchases = purchases;
      dailyProfit = profit;
      totalSales = total;
      totalPurchases = totalPurch;
      totalProfit = totalProf;
      isLoading = false;
    });
  }

  void _selectDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: selectedDate,
      firstDate: DateTime(2024),
      lastDate: DateTime.now(),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            textTheme: const TextTheme(
              headlineSmall: TextStyle(fontSize: 20),
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null && picked != selectedDate) {
      setState(() => selectedDate = picked);
      await _loadData();
    }
  }

  @override
  Widget build(BuildContext context) {
    NumberFormat currencyFormat = NumberFormat('#,##0.00', 'ar');

    return Scaffold(
      appBar: AppBar(
        title: const Text('لوحة القيادة المالية'),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.info_outline),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const DeveloperScreen()),
            ),
          ),
        ],
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Date Section
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            const Text(
                              'التاريخ',
                              style: TextStyle(fontSize: 14, color: Colors.grey),
                              textDirection: TextDirection.rtl,
                            ),
                            const SizedBox(height: 8),
                            InkWell(
                              onTap: _selectDate,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  const Icon(Icons.calendar_today),
                                  Text(
                                    DateFormat('dd/MM/yyyy', 'ar').format(selectedDate),
                                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Daily Section
                    const Text(
                      'بيانات اليوم',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      textDirection: TextDirection.rtl,
                    ),
                    const SizedBox(height: 12),
                    _buildFinancialCard(
                      'إجمالي المبيعات اليومية',
                      '${currencyFormat.format(dailySales)} دج',
                      Colors.green,
                    ),
                    const SizedBox(height: 8),
                    _buildFinancialCard(
                      'مصاريف الغروسيس اليومية',
                      '${currencyFormat.format(dailyPurchases)} دج',
                      Colors.orange,
                    ),
                    const SizedBox(height: 8),
                    _buildFinancialCard(
                      'صافي الربح اليومي',
                      '${currencyFormat.format(dailyProfit)} دج',
                      dailyProfit >= 0 ? Colors.blue : Colors.red,
                    ),
                    const SizedBox(height: 24),

                    // Cumulative Section
                    const Text(
                      'البيانات التراكمية',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      textDirection: TextDirection.rtl,
                    ),
                    const SizedBox(height: 12),
                    _buildFinancialCard(
                      'إجمالي المبيعات التراكمية',
                      '${currencyFormat.format(totalSales)} دج',
                      Colors.green,
                    ),
                    const SizedBox(height: 8),
                    _buildFinancialCard(
                      'إجمالي مصاريف الغروسيس',
                      '${currencyFormat.format(totalPurchases)} دج',
                      Colors.orange,
                    ),
                    const SizedBox(height: 8),
                    _buildFinancialCard(
                      'صافي الربح التراكمي',
                      '${currencyFormat.format(totalProfit)} دج',
                      totalProfit >= 0 ? Colors.blue : Colors.red,
                    ),
                    const SizedBox(height: 16),

                    // Refresh Button
                    ElevatedButton.icon(
                      onPressed: _loadData,
                      icon: const Icon(Icons.refresh),
                      label: const Text('تحديث البيانات'),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ],
                ),
              ),
            ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: 0,
        onTap: (index) {
          if (index == 1) {
            Navigator.push(context, MaterialPageRoute(builder: (_) => const QuickSaleScreen()));
          } else if (index == 2) {
            Navigator.push(context, MaterialPageRoute(builder: (_) => const ProductsScreen()));
          } else if (index == 3) {
            Navigator.push(context, MaterialPageRoute(builder: (_) => const PurchaseInvoiceScreen()));
          }
        },
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.dashboard), label: 'القيادة'),
          BottomNavigationBarItem(icon: Icon(Icons.shopping_cart), label: 'بيع سريع'),
          BottomNavigationBarItem(icon: Icon(Icons.inventory), label: 'المنتجات'),
          BottomNavigationBarItem(icon: Icon(Icons.receipt), label: 'الغروسيس'),
        ],
      ),
    );
  }

  Widget _buildFinancialCard(String title, String amount, Color color) {
    return Card(
      elevation: 2,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          gradient: LinearGradient(
            colors: [color.withOpacity(0.1), color.withOpacity(0.05)],
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                title,
                style: const TextStyle(fontSize: 14, color: Colors.grey, fontWeight: FontWeight.w500),
                textDirection: TextDirection.rtl,
              ),
              const SizedBox(height: 8),
              Text(
                amount,
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: color),
                textDirection: TextDirection.rtl,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ==================== QUICK SALE SCREEN ====================
class QuickSaleScreen extends StatefulWidget {
  const QuickSaleScreen({Key? key}) : super(key: key);

  @override
  State<QuickSaleScreen> createState() => _QuickSaleScreenState();
}

class _QuickSaleScreenState extends State<QuickSaleScreen> {
  final dbHelper = DatabaseHelper();
  final barcodeController = TextEditingController();
  final quantityController = TextEditingController(text: '1');
  Map<String, dynamic>? selectedProduct;
  List<Map<String, dynamic>> products = [];

  @override
  void initState() {
    super.initState();
    _loadProducts();
  }

  Future<void> _loadProducts() async {
    final data = await dbHelper.getProducts();
    setState(() => products = data);
  }

  Future<void> _searchBarcode() async {
    if (barcodeController.text.isEmpty) return;
    final product = await dbHelper.getProductByBarcode(barcodeController.text);
    setState(() => selectedProduct = product);
    if (product == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('❌ المنتج غير موجود')),
      );
    }
  }

  Future<void> _completeSale() async {
    if (selectedProduct == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('❌ اختر منتجاً أولاً')),
      );
      return;
    }

    double quantity = double.tryParse(quantityController.text) ?? 1;
    if (quantity <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('❌ الكمية غير صحيحة')),
      );
      return;
    }

    if (quantity > (selectedProduct!['stock_quantity'] as double)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('❌ الكمية المتوفرة غير كافية')),
      );
      return;
    }

    double totalPrice = quantity * (selectedProduct!['selling_price'] as double);
    await dbHelper.insertSale(selectedProduct!['id'] as int, quantity, totalPrice);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('✅ تم البيع بنجاح - ${NumberFormat('#,##0.00', 'ar').format(totalPrice)} دج')),
    );

    setState(() {
      selectedProduct = null;
      barcodeController.clear();
      quantityController.text = '1';
    });
    _loadProducts();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('البيع السريع بالباركود')),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Barcode Input
              TextField(
                controller: barcodeController,
                decoration: InputDecoration(
                  labelText: 'رمز الباركود',
                  border: OutlineInputBorder(),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.search),
                    onPressed: _searchBarcode,
                  ),
                ),
                textDirection: TextDirection.rtl,
              ),
              const SizedBox(height: 16),

              // Product Info Card
              if (selectedProduct != null)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'المنتج: ${selectedProduct!['name']}',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                          textDirection: TextDirection.rtl,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'السعر: ${NumberFormat('#,##0.00', 'ar').format(selectedProduct!['selling_price'])} دج',
                          style: const TextStyle(fontSize: 14),
                          textDirection: TextDirection.rtl,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'المخزون: ${selectedProduct!['stock_quantity']}',
                          style: const TextStyle(fontSize: 14),
                          textDirection: TextDirection.rtl,
                        ),
                      ],
                    ),
                  ),
                )
              else
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'لم يتم اختيار منتج',
                      style: TextStyle(fontSize: 16, color: Colors.grey),
                      textAlign: TextAlign.center,
                      textDirection: TextDirection.rtl,
                    ),
                  ),
                ),
              const SizedBox(height: 16),

              // Quantity Input
              TextField(
                controller: quantityController,
                decoration: const InputDecoration(
                  labelText: 'الكمية',
                  border: OutlineInputBorder(),
                ),
                keyboardType: TextInputType.numberWithOptions(decimal: true),
                textDirection: TextDirection.rtl,
              ),
              const SizedBox(height: 16),

              // Complete Sale Button
              ElevatedButton(
                onPressed: _completeSale,
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  backgroundColor: Colors.green,
                ),
                child: const Text(
                  'إتمام البيع',
                  style: TextStyle(fontSize: 16, color: Colors.white),
                ),
              ),
              const SizedBox(height: 24),

              // Products List
              const Text(
                'قائمة المنتجات',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                textDirection: TextDirection.rtl,
              ),
              const SizedBox(height: 12),
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: products.length,
                itemBuilder: (context, index) {
                  final product = products[index];
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      title: Text(
                        product['name'] as String,
                        textDirection: TextDirection.rtl,
                      ),
                      subtitle: Text(
                        'السعر: ${NumberFormat('#,##0.00', 'ar').format(product['selling_price'])} دج',
                        textDirection: TextDirection.rtl,
                      ),
                      trailing: ElevatedButton(
                        onPressed: () {
                          setState(() {
                            selectedProduct = product;
                            barcodeController.text = product['barcode'];
                            quantityController.text = '1';
                          });
                        },
                        child: const Text('اختيار'),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: 1,
        onTap: (index) {
          if (index == 0) {
            Navigator.pop(context);
          } else if (index == 2) {
            Navigator.push(context, MaterialPageRoute(builder: (_) => const ProductsScreen()));
          } else if (index == 3) {
            Navigator.push(context, MaterialPageRoute(builder: (_) => const PurchaseInvoiceScreen()));
          }
        },
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.dashboard), label: 'القيادة'),
          BottomNavigationBarItem(icon: Icon(Icons.shopping_cart), label: 'بيع سريع'),
          BottomNavigationBarItem(icon: Icon(Icons.inventory), label: 'المنتجات'),
          BottomNavigationBarItem(icon: Icon(Icons.receipt), label: 'الغروسيس'),
        ],
      ),
    );
  }
}

// ==================== PRODUCTS SCREEN ====================
class ProductsScreen extends StatefulWidget {
  const ProductsScreen({Key? key}) : super(key: key);

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  final dbHelper = DatabaseHelper();
  List<Map<String, dynamic>> products = [];

  @override
  void initState() {
    super.initState();
    _loadProducts();
  }

  Future<void> _loadProducts() async {
    final data = await dbHelper.getProducts();
    setState(() => products = data);
  }

  void _showProductForm({Map<String, dynamic>? product}) {
    final nameController = TextEditingController(text: product?['name'] as String? ?? '');
    final barcodeController = TextEditingController(text: product?['barcode'] as String? ?? '');
    final priceController = TextEditingController(text: (product?['selling_price'] as double?)?.toString() ?? '');
    final quantityController = TextEditingController(text: (product?['stock_quantity'] as double?)?.toString() ?? '');

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(product == null ? 'إضافة منتج' : 'تعديل منتج'),
        content: SingleChildScrollView(
          child: Column(
            children: [
              TextField(
                controller: nameController,
                decoration: const InputDecoration(labelText: 'اسم المنتج'),
              ),
              TextField(
                controller: barcodeController,
                decoration: const InputDecoration(labelText: 'رمز الباركود'),
              ),
              TextField(
                controller: priceController,
                decoration: const InputDecoration(labelText: 'سعر البيع'),
                keyboardType: TextInputType.number,
              ),
              TextField(
                controller: quantityController,
                decoration: const InputDecoration(labelText: 'الكمية'),
                keyboardType: TextInputType.number,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (nameController.text.isEmpty || barcodeController.text.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('❌ ملء جميع الحقول إلزامي')),
                );
                return;
              }
              if (product == null) {
                await dbHelper.insertProduct(
                  nameController.text,
                  barcodeController.text,
                  double.parse(priceController.text),
                  double.parse(quantityController.text),
                );
              } else {
                await dbHelper.updateProduct(
                  product['id'] as int,
                  nameController.text,
                  barcodeController.text,
                  double.parse(priceController.text),
                  double.parse(quantityController.text),
                );
              }
              _loadProducts();
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(product == null ? '✅ تم الإضافة بنجاح' : '✅ تم التعديل بنجاح')),
              );
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }

  void _deleteProduct(int id) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تأكيد الحذف'),
        content: const Text('هل أنت متأكد من حذف هذا المنتج؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () async {
              await dbHelper.deleteProduct(id);
              _loadProducts();
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('✅ تم الحذف بنجاح')),
              );
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('حذف', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('إدارة المنتجات')),
      body: ListView.builder(
        itemCount: products.length,
        itemBuilder: (context, index) {
          final product = products[index];
          return Card(
            margin: const EdgeInsets.all(8),
            child: ListTile(
              title: Text(
                product['name'] as String,
                textDirection: TextDirection.rtl,
              ),
              subtitle: Text(
                'الباركود: ${product['barcode']} | السعر: ${NumberFormat('#,##0.00', 'ar').format(product['selling_price'])} دج | المخزون: ${product['stock_quantity']}',
                textDirection: TextDirection.rtl,
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.edit, color: Colors.blue),
                    onPressed: () => _showProductForm(product: product),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete, color: Colors.red),
                    onPressed: () => _deleteProduct(product['id'] as int),
                  ),
                ],
              ),
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showProductForm(),
        backgroundColor: const Color(0xFF2E7D32),
        child: const Icon(Icons.add),
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: 2,
        onTap: (index) {
          if (index == 0) {
            Navigator.pop(context);
          } else if (index == 1) {
            Navigator.push(context, MaterialPageRoute(builder: (_) => const QuickSaleScreen()));
          } else if (index == 3) {
            Navigator.push(context, MaterialPageRoute(builder: (_) => const PurchaseInvoiceScreen()));
          }
        },
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.dashboard), label: 'القيادة'),
          BottomNavigationBarItem(icon: Icon(Icons.shopping_cart), label: 'بيع سريع'),
          BottomNavigationBarItem(icon: Icon(Icons.inventory), label: 'المنتجات'),
          BottomNavigationBarItem(icon: Icon(Icons.receipt), label: 'الغروسيس'),
        ],
      ),
    );
  }
}

// ==================== PURCHASE INVOICE SCREEN ====================
class PurchaseInvoiceScreen extends StatefulWidget {
  const PurchaseInvoiceScreen({Key? key}) : super(key: key);

  @override
  State<PurchaseInvoiceScreen> createState() => _PurchaseInvoiceScreenState();
}

class _PurchaseInvoiceScreenState extends State<PurchaseInvoiceScreen> {
  final dbHelper = DatabaseHelper();
  final descriptionController = TextEditingController();
  List<Map<String, dynamic>> products = [];
  List<Map<String, dynamic>> invoiceItems = [];
  Map<String, dynamic>? selectedProduct;
  double quantity = 1;
  double unitPrice = 0;
  List<Map<String, dynamic>> recentInvoices = [];

  @override
  void initState() {
    super.initState();
    _loadProducts();
    _loadRecentInvoices();
  }

  Future<void> _loadProducts() async {
    final data = await dbHelper.getProducts();
    setState(() => products = data);
  }

  Future<void> _loadRecentInvoices() async {
    final data = await dbHelper.getLatestPurchases();
    setState(() => recentInvoices = data);
  }

  void _addItem() {
    if (selectedProduct == null || quantity <= 0 || unitPrice <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('❌ تحقق من جميع الحقول')),
      );
      return;
    }

    setState(() {
      invoiceItems.add({
        'product_id': selectedProduct!['id'],
        'product_name': selectedProduct!['name'],
        'quantity': quantity,
        'unit_price': unitPrice,
      });
      selectedProduct = null;
      quantity = 1;
      unitPrice = 0;
    });
  }

  void _removeItem(int index) {
    setState(() => invoiceItems.removeAt(index));
  }

  Future<void> _saveInvoice() async {
    if (invoiceItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('❌ أضف عناصر للفاتورة')),
      );
      return;
    }

    double total = 0;
    for (var item in invoiceItems) {
      total += (item['quantity'] as double) * (item['unit_price'] as double);
    }

    await dbHelper.insertPurchase(
      descriptionController.text,
      total,
      invoiceItems,
    );

    setState(() {
      descriptionController.clear();
      invoiceItems.clear();
      selectedProduct = null;
    });
    _loadRecentInvoices();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('✅ تم حفظ الفاتورة - إجمالي: ${NumberFormat('#,##0.00', 'ar').format(total)} دج')),
    );
  }

  @override
  Widget build(BuildContext context) {
    double totalInvoice = 0;
    for (var item in invoiceItems) {
      totalInvoice += (item['quantity'] as double) * (item['unit_price'] as double);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('فواتير الغروسيس')),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Description
              TextField(
                controller: descriptionController,
                decoration: const InputDecoration(
                  labelText: 'وصف الفاتورة (اختياري)',
                  border: OutlineInputBorder(),
                ),
                textDirection: TextDirection.rtl,
              ),
              const SizedBox(height: 16),

              // Product Selection
              DropdownButtonFormField<Map<String, dynamic>>(
                value: selectedProduct,
                decoration: const InputDecoration(
                  labelText: 'اختر المنتج',
                  border: OutlineInputBorder(),
                ),
                items: products
                    .map((p) => DropdownMenuItem(
                          value: p,
                          child: Text(p['name'] as String),
                        ))
                    .toList(),
                onChanged: (value) {
                  setState(() => selectedProduct = value);
                },
              ),
              const SizedBox(height: 12),

              // Quantity
              TextField(
                decoration: const InputDecoration(
                  labelText: 'الكمية',
                  border: OutlineInputBorder(),
                ),
                keyboardType: TextInputType.number,
                onChanged: (value) => quantity = double.tryParse(value) ?? 1,
              ),
              const SizedBox(height: 12),

              // Unit Price
              TextField(
                decoration: const InputDecoration(
                  labelText: 'سعر الوحدة',
                  border: OutlineInputBorder(),
                ),
                keyboardType: TextInputType.number,
                onChanged: (value) => unitPrice = double.tryParse(value) ?? 0,
              ),
              const SizedBox(height: 12),

              // Add Button
              ElevatedButton(
                onPressed: _addItem,
                child: const Text('إضافة'),
              ),
              const SizedBox(height: 24),

              // Invoice Items
              if (invoiceItems.isNotEmpty) ...[]
              else
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'لم تضف عناصر بعد',
                      style: TextStyle(fontSize: 14, color: Colors.grey),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: invoiceItems.length,
                itemBuilder: (context, index) {
                  final item = invoiceItems[index];
                  return Card(
                    child: ListTile(
                      title: Text(
                        item['product_name'] as String,
                        textDirection: TextDirection.rtl,
                      ),
                      subtitle: Text(
                        'الكمية: ${item['quantity']} | السعر: ${NumberFormat('#,##0.00', 'ar').format(item['unit_price'])} دج | المجموع: ${NumberFormat('#,##0.00', 'ar').format((item['quantity'] as double) * (item['unit_price'] as double))} دج',
                        textDirection: TextDirection.rtl,
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete, color: Colors.red),
                        onPressed: () => _removeItem(index),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 16),

              // Total
              Card(
                elevation: 2,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'الإجمالي: ${NumberFormat('#,##0.00', 'ar').format(totalInvoice)} دج',
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                    textDirection: TextDirection.rtl,
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Save Button
              ElevatedButton(
                onPressed: _saveInvoice,
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  backgroundColor: Colors.green,
                ),
                child: const Text(
                  'حفظ الفاتورة',
                  style: TextStyle(fontSize: 16, color: Colors.white),
                ),
              ),
              const SizedBox(height: 24),

              // Recent Invoices
              const Text(
                'آخر الفواتير',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                textDirection: TextDirection.rtl,
              ),
              const SizedBox(height: 12),
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: recentInvoices.length,
                itemBuilder: (context, index) {
                  final invoice = recentInvoices[index];
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      title: Text(
                        invoice['description'] ?? 'بدون وصف',
                        textDirection: TextDirection.rtl,
                      ),
                      subtitle: Text(
                        '${invoice['date']} | الإجمالي: ${NumberFormat('#,##0.00', 'ar').format(invoice['total_amount'])} دج',
                        textDirection: TextDirection.rtl,
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: 3,
        onTap: (index) {
          if (index == 0) {
            Navigator.pop(context);
          } else if (index == 1) {
            Navigator.push(context, MaterialPageRoute(builder: (_) => const QuickSaleScreen()));
          } else if (index == 2) {
            Navigator.push(context, MaterialPageRoute(builder: (_) => const ProductsScreen()));
          }
        },
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.dashboard), label: 'القيادة'),
          BottomNavigationBarItem(icon: Icon(Icons.shopping_cart), label: 'بيع سريع'),
          BottomNavigationBarItem(icon: Icon(Icons.inventory), label: 'المنتجات'),
          BottomNavigationBarItem(icon: Icon(Icons.receipt), label: 'الغروسيس'),
        ],
      ),
    );
  }
}

// ==================== DEVELOPER SCREEN ====================
class DeveloperScreen extends StatelessWidget {
  const DeveloperScreen({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('شاشة المطور'),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Developer Card
              Card(
                elevation: 4,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    gradient: LinearGradient(
                      colors: [Colors.green.shade50, Colors.green.shade100],
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Text(
                          'أحمد عزيبي',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF2E7D32),
                          ),
                          textDirection: TextDirection.rtl,
                        ),
                        const Text(
                          'Ahmed Azibi',
                          style: TextStyle(
                            fontSize: 16,
                            color: Colors.grey,
                            fontWeight: FontWeight.w500,
                          ),
                          textDirection: TextDirection.ltr,
                        ),
                        const SizedBox(height: 16),
                        _buildInfoRow('العمر', '19 سنة'),
                        _buildInfoRow('تاريخ الميلاد', '26 يونيو 2005'),
                        _buildInfoRow('الموقع', 'عيسر، بومرداس، الجزائر'),
                        _buildInfoRow('مكان الولادة', 'عين طاية، الجزائر العاصمة'),
                        _buildInfoRow('الجامعة', 'المدرسة الوطنية العليا للري (ENHS)'),
                        _buildInfoRow('الشهادات', 'CDE NATIONAL'),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // Skills Section
              const Text(
                'المهارات التقنية',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                textDirection: TextDirection.rtl,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.end,
                children: [
                  _buildSkillChip('Python', Colors.blue),
                  _buildSkillChip('T-SQL', Colors.purple),
                  _buildSkillChip('MATLAB', Colors.orange),
                  _buildSkillChip('AutoCAD', Colors.red),
                  _buildSkillChip('Flutter', Colors.cyan),
                  _buildSkillChip('SQLite', Colors.teal),
                  _buildSkillChip('Database Design', Colors.indigo),
                  _buildSkillChip('Triggers', Colors.pink),
                  _buildSkillChip('Stored Procedures', Colors.amber),
                ],
              ),
              const SizedBox(height: 24),

              // App Info
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      const Text(
                        'معلومات التطبيق',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        textDirection: TextDirection.rtl,
                      ),
                      const SizedBox(height: 12),
                      _buildInfoRow('اسم التطبيق', '7anout'),
                      _buildInfoRow('الإصدار', '1.0.0'),
                      _buildInfoRow('الوصف', 'تطبيق إدارة متجر غير متصل بالإنترنت'),
                      _buildInfoRow('اللغة', 'العربية (RTL)'),
                      _buildInfoRow('قاعدة البيانات', 'SQLite'),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // Copyright
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF2E7D32).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFF2E7D32), width: 1),
                ),
                child: const Text(
                  '© 2026 7anout - جميع الحقوق محفوظة',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF2E7D32),
                  ),
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.rtl,
                ),
              ),
              const SizedBox(height: 16),

              // Back Button
              ElevatedButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('العودة إلى لوحة القيادة'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Text(
            value,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            textDirection: TextDirection.rtl,
          ),
          const SizedBox(width: 12),
          Text(
            '$label:',
            style: const TextStyle(fontSize: 14, color: Colors.grey),
            textDirection: TextDirection.rtl,
          ),
        ],
      ),
    );
  }

  Widget _buildSkillChip(String skill, Color color) {
    return Chip(
      label: Text(
        skill,
        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
      ),
      backgroundColor: color,
      elevation: 2,
    );
  }
}
