import 'package:flutter/material.dart';
import 'package:liver/core/data/app_db.dart';
import 'package:firebase_auth/firebase_auth.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeAnimation;

  int propertiesCount = 0;
  int apartmentsCount = 0;
  int rentedApartments = 0;
  int emptyApartments = 0;

  double totalRent = 0;
  bool _incomeVisible = true;
  bool isLoading = true;

  String get userId => FirebaseAuth.instance.currentUser?.uid ?? '';

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(
        milliseconds: 700,
      ),
    );

    _fadeAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeInOut,
    );

    _controller.forward();

    loadDashboard();
  }

  @override
  void dispose() {
    _controller.dispose();

    super.dispose();
  }

  // ================== LOAD ==================

  Future<void> loadDashboard() async {
    setState(() => isLoading = true);

    try {
      // الاستعلامات الثلاثة تُرسل معاً بدل انتظار كل واحد بعد الآخر
      final db = AppDb.instance;
      final results = await Future.wait([
        db.collection('properties').where('userId', isEqualTo: userId).get(),
        db.collection('apartments').where('userId', isEqualTo: userId).get(),
        db.collection('contracts').where('userId', isEqualTo: userId).get(),
      ]);

      final propertiesSnapshot = results[0];
      final apartmentsSnapshot = results[1];
      final contractsSnapshot = results[2];

      propertiesCount = propertiesSnapshot.docs.length;

      apartmentsCount = apartmentsSnapshot.docs.length;

      rentedApartments = contractsSnapshot.docs.length;

      emptyApartments = apartmentsCount - rentedApartments;

      totalRent = 0;

      for (var doc in contractsSnapshot.docs) {
        final data = Map<String, dynamic>.from(
          doc.data(),
        );

        final amount = double.tryParse(
              data['rentAmount']?.toString() ?? '0',
            ) ??
            0;

        totalRent += amount;
      }

      debugPrint(
        "🔥 Total Rent: $totalRent",
      );
    } catch (e) {
      debugPrint(
        "Dashboard Error: $e",
      );
    }

    if (mounted) {
      setState(() {
        isLoading = false;
      });
    }
  }

  // ================== CARD ==================

  Widget buildCard({
    required String title,
    required String value,
    required IconData icon,
    required List<Color> colors,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(30),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
        boxShadow: [
          BoxShadow(
            color: colors.first.withValues(alpha: 
              0.35,
            ),
            blurRadius: 22,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(
                    18,
                  ),
                ),
                child: Icon(
                  icon,
                  color: Colors.white,
                  size: 28,
                ),
              ),
              const Spacer(),
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      value,
                      maxLines: 1,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: value.length > 10 ? 18 : 28,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const Spacer(),
          Text(
            title,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 
                0.9,
              ),
              fontSize: 17,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  // ================== QUICK BUTTON ==================

  Widget buildQuickButton({
    required String title,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return SizedBox(
      width: 170,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 120,
          margin: const EdgeInsets.symmetric(
            horizontal: 6,
          ),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(26),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.08),
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                color: Colors.white,
                size: 36,
              ),
              const SizedBox(height: 14),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ================== PAGE ==================

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final width = size.width;

    final bool isMobile = width < 600;
    final bool isTablet = width >= 600 && width < 1100;
    final bool isDesktop = width >= 1100;

    return Scaffold(
      body: FadeTransition(
        opacity: _fadeAnimation,
        child: Stack(
          children: [
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xff020617),
                    Color(0xff0f172a),
                    Color(0xff1e1b4b),
                  ],
                ),
              ),
            ),
            Positioned(
              top: -80,
              left: -60,
              child: Container(
                width: 220,
                height: 220,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.blue.withValues(alpha: 0.15),
                ),
              ),
            ),
            Positioned(
              bottom: -120,
              right: -80,
              child: Container(
                width: 280,
                height: 280,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.purple.withValues(alpha: 0.15),
                ),
              ),
            ),
            SafeArea(
              child: isLoading
                  ? const Center(
                      child: CircularProgressIndicator(
                        color: Colors.white,
                      ),
                    )
                  : SingleChildScrollView(
                      padding: EdgeInsets.symmetric(
                        horizontal: isDesktop
                            ? width * 0.15
                            : isTablet
                                ? width * 0.08
                                : 20,
                        vertical: 20,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // 🔥 HEADER
                          Row(
                            children: [
                              // ✅ سهم الرجوع
                              Container(
                                margin: const EdgeInsets.only(right: 14),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: IconButton(
                                  onPressed: () => Navigator.pop(context),
                                  icon: const Icon(
                                    Icons.arrow_back_ios_new_rounded,
                                    color: Colors.white,
                                  ),
                                ),
                              ),

                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      "مرحباً 👋",
                                      style: TextStyle(
                                        color: Colors.white.withValues(alpha: 0.7),
                                        fontSize: 16,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      "لوحة التحكم",
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: isMobile ? 28 : 36,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                              Container(
                                width: 60,
                                height: 60,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(
                                    20,
                                  ),
                                  gradient: const LinearGradient(
                                    colors: [
                                      Color(0xff06b6d4),
                                      Color(0xff2563eb),
                                    ],
                                  ),
                                ),
                                child: const Icon(
                                  Icons.dashboard,
                                  color: Colors.white,
                                  size: 32,
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 35),

                          // 🔥 GRID
                          GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: isDesktop
                                  ? 4
                                  : isTablet
                                      ? 3
                                      : 2,
                              crossAxisSpacing: 16,
                              mainAxisSpacing: 16,
                              childAspectRatio: isMobile ? 0.92 : 1.05,
                            ),
                            itemCount: 5,
                            itemBuilder: (context, index) {
                              final items = [
                                buildCard(
                                  title: "العقارات",
                                  value: propertiesCount.toString(),
                                  icon: Icons.home_work,
                                  colors: const [
                                    Color(0xff2563eb),
                                    Color(0xff06b6d4),
                                  ],
                                ),
                                buildCard(
                                  title: "الشقق",
                                  value: apartmentsCount.toString(),
                                  icon: Icons.apartment,
                                  colors: const [
                                    Color(0xff7c3aed),
                                    Color(0xffa855f7),
                                  ],
                                ),
                                buildCard(
                                  title: "الشاغرة",
                                  value: emptyApartments.toString(),
                                  icon: Icons.meeting_room,
                                  colors: const [
                                    Color(0xffea580c),
                                    Color(0xfff97316),
                                  ],
                                ),
                                buildCard(
                                  title: "المؤجرة",
                                  value: rentedApartments.toString(),
                                  icon: Icons.people,
                                  colors: const [
                                    Color(0xff16a34a),
                                    Color(0xff22c55e),
                                  ],
                                ),
                                buildCard(
                                  title: "الإيجارات",
                                  value: "${totalRent.toStringAsFixed(0)} ر.س",
                                  icon: Icons.payments_rounded,
                                  colors: const [
                                    Color(0xff0f766e),
                                    Color(0xff14b8a6),
                                  ],
                                ),
                              ];

                              return items[index];
                            },
                          ),

                          const SizedBox(height: 40),

                          // 🔥 بطاقة الإيراد السنوي
                          GestureDetector(
                            onTap: () => setState(
                                () => _incomeVisible = !_incomeVisible),
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 24, vertical: 20),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(24),
                                gradient: const LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    Color(0xFF0f766e),
                                    Color(0xFF14b8a6),
                                  ],
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF14b8a6)
                                        .withValues(alpha: 0.35),
                                    blurRadius: 22,
                                    offset: const Offset(0, 10),
                                  ),
                                ],
                              ),
                              child: Row(
                                textDirection: TextDirection.rtl,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    child: const Icon(
                                      Icons.trending_up_rounded,
                                      color: Colors.white,
                                      size: 28,
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          "الإيراد السنوي",
                                          style: TextStyle(
                                            color: Colors.white70,
                                            fontSize: 13,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        AnimatedSwitcher(
                                          duration:
                                              const Duration(milliseconds: 250),
                                          child: _incomeVisible
                                              ? Text(
                                                  "${totalRent.toStringAsFixed(0)} ر.س",
                                                  key: const ValueKey(
                                                      'inc_visible'),
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 26,
                                                    fontWeight: FontWeight.bold,
                                                    letterSpacing: 0.5,
                                                  ),
                                                )
                                              : const Text(
                                                  '•••••• ر.س',
                                                  key: ValueKey('inc_hidden'),
                                                  style: TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 26,
                                                    fontWeight: FontWeight.bold,
                                                    letterSpacing: 4,
                                                  ),
                                                ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(
                                    _incomeVisible
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                    color: Colors.white70,
                                    size: 22,
                                  ),
                                ],
                              ),
                            ),
                          ),

                          const SizedBox(height: 40),

                          const Text(
                            "اختصارات سريعة",
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                            ),
                          ),

                          const SizedBox(height: 20),

                          Wrap(
                            spacing: 14,
                            runSpacing: 14,
                            children: [
                              buildQuickButton(
                                title: "من نحن",
                                icon: Icons.info_outline_rounded,
                                onTap: () {},
                              ),
                              buildQuickButton(
                                title: "الدعم الفني",
                                icon: Icons.support_agent_rounded,
                                onTap: () {},
                              ),
                              buildQuickButton(
                                title: "تقييم التطبيق",
                                icon: Icons.star_rounded,
                                onTap: () {},
                              ),
                            ],
                          ),

                          const SizedBox(height: 40),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
