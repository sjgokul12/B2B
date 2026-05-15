// In bottom.dart, modify the Bot class

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:smm_power_solutions/home/cart.dart';
import 'package:smm_power_solutions/home/categories.dart';
import 'package:smm_power_solutions/home/homepage.dart';
// import 'package:smm_power_solutions/home/reward_screen.dart';
// import 'package:smm_power_solutions/home/rewards_popup.dart';
import 'package:provider/provider.dart';
import 'package:smm_power_solutions/models/cart_model.dart';

class Bot extends StatefulWidget {
  final int initialIndex;
  final bool showRewardsPopup;
  final Widget? body; // Add this to accept custom body content

  const Bot({
    super.key,
    this.initialIndex = 0,
    this.showRewardsPopup = false,
    this.body, // New parameter
  });

  @override
  State<Bot> createState() => _BotState();
}

class _BotState extends State<Bot> {
  late int _selectedIndex;

  @override
  void initState() {
    super.initState();
    _selectedIndex = widget.initialIndex;

    // ❌ Rewards popup disabled
    // if (widget.showRewardsPopup && widget.initialIndex == 0) {
    //   SchedulerBinding.instance.addPostFrameCallback((_) {
    //     if (mounted) {
    //       showDialog(
    //         context: context,
    //         barrierDismissible: false,
    //         builder: (BuildContext dialogContext) =>
    //             const RewardsPopup(coinsEarned: 100),
    //       );
    //     }
    //   });
    // }
  }

  @override
  void didUpdateWidget(covariant Bot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialIndex != oldWidget.initialIndex) {
      setState(() {
        _selectedIndex = widget.initialIndex;
      });
    }
  }

  void _onItemTapped(int index) {
    if (widget.body != null) {
      // If we are on a page with a custom body (like ProductDetailPage),
      // we need to navigate back to the main app shell (Bot) with the selected tab.
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (context) => Bot(initialIndex: index)),
        (route) => false,
      );
    } else {
      setState(() {
        _selectedIndex = index;
      });
    }
  }

// In bottom.dart, update the Bot widget's build method

@override
Widget build(BuildContext context) {
  return PopScope(
    canPop: _selectedIndex == 0,
    onPopInvoked: (didPop) {
      if (didPop) return;
      if (_selectedIndex != 0) {
        setState(() {
          _selectedIndex = 0;
        });
      }
    },
    child: Scaffold(
      body: widget.body ?? IndexedStack(
        index: _selectedIndex,
        children: [
          HomePage(
            onCategoryViewAll: () {
              _onItemTapped(1);
            },
          ),
          const ProductCategoriesScreen(),
          const Cart(),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          boxShadow: [
            BoxShadow(
              color: const Color(0xff1A1A1A).withOpacity(0.2),
              spreadRadius: 1,
              blurRadius: 6,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: BottomNavigationBar(
          currentIndex: _selectedIndex,
          selectedItemColor: const Color(0xff1E3A5F),
          unselectedItemColor: const Color(0xff575757),
          onTap: _onItemTapped,
          type: BottomNavigationBarType.fixed,
          selectedLabelStyle: GoogleFonts.poppins(
            fontWeight: FontWeight.w600,
            fontSize: 12,
          ),
          unselectedLabelStyle: GoogleFonts.poppins(
            fontWeight: FontWeight.w400,
            fontSize: 12,
          ),
          items: [
            BottomNavigationBarItem(
              icon: Image.asset(
                'assets/home.png',
                width: 24,
                height: 24,
                color: _selectedIndex == 0
                    ? const Color(0xff1E3A5F)
                    : const Color(0xff575757),
              ),
              label: "Home",
            ),
            BottomNavigationBarItem(
              icon: Image.asset(
                'assets/cat.png',
                width: 24,
                height: 24,
                color: _selectedIndex == 1
                    ? const Color(0xff1E3A5F)
                    : const Color(0xff575757),
              ),
              label: "Categories",
            ),
            BottomNavigationBarItem(
              icon: Consumer<CartModel>(
                builder: (context, cart, child) {
                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Image.asset(
                        'assets/cart.png',
                        width: 24,
                        height: 24,
                        color: _selectedIndex == 2
                            ? const Color(0xff1E3A5F)
                            : const Color(0xff575757),
                      ),
                      if (cart.totalItemCount > 0)
                        Positioned(
                          right: -4,
                          top: -4,
                          child: Container(
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              color: Colors.red,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            constraints: const BoxConstraints(
                              minWidth: 14,
                              minHeight: 14,
                            ),
                            child: Text(
                              cart.totalItemCount > 9
                                  ? '9+'
                                  : cart.totalItemCount.toString(),
                              style: GoogleFonts.poppins(
                                color: Colors.white,
                                fontSize: 8,
                                fontWeight: FontWeight.bold,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
              label: "Cart",
            ),
          ],
        ),
      ),
    ),
  );
}


}
