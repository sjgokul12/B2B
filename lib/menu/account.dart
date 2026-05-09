import 'package:flutter/cupertino.dart'; // For CupertinoIcons, if used
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart'; // For custom fonts
import 'package:dotted_border/dotted_border.dart'; // For dotted borders
// Assuming this page exists
// Assuming this page exists
// Assuming this page exists
import 'package:provider/provider.dart'; // For state management
// Your custom KYC image provider
// Essential for Uint8List, which holds raw image data

import 'package:smm_power_solutions/models/kyc_business_model.dart';
import 'package:smm_power_solutions/login/kyc.dart'; // Import kyc for navigating to KYC edit page

// NEW: Import the VerificationWarningPopup and Helper
import 'package:smm_power_solutions/common/verification_warning_popup.dart'; // Adjust path if different
import '../common/common_app_bar.dart';
// Import Bot for navigation (for back button functionality)
import '../home/theme_mode_provider.dart'; // Import ThemeModeProvider


class MyAccountPage extends StatelessWidget {
  const MyAccountPage({super.key});

  @override
  Widget build(BuildContext context) {
    final themeMode = Provider.of<ThemeModeProvider>(context).themeMode;
    final isDarkMode = themeMode == ThemeMode.dark;

    final orange = const Color(0xff1A1A1A); 

    // Define colors based on theme
    final Color gradientStartColor = isDarkMode ? const Color(0xff1A1A1A) : const Color(0xffFFFFFF);
    final Color gradientEndColor = isDarkMode ? const Color(0xff1A1A1A) : const Color(0xffFFFFFF);
    final Color textColor = isDarkMode ? Colors.white : const Color(0xDD1A1A1A);
    final Color subtitleColor = isDarkMode ? Colors.white70 : const Color(0x8A1A1A1A);
    final Color dottedBorderColor = isDarkMode ? Colors.red.shade300 : Colors.red;
    final Color businessDetailCheckColor = isDarkMode ? Colors.green.shade300 : Colors.green;
    final Color licenseBorderColor = isDarkMode ? Colors.green.shade300 : Colors.green;
    final Color licenseNotUploadedBgColor = isDarkMode ? Colors.grey[800]! : Colors.grey.shade200;
    final Color licenseNotUploadedIconColor = isDarkMode ? Colors.grey[400]! : Colors.grey[400]!;
    final Color licenseNotUploadedTextColor = isDarkMode ? Colors.grey[500]! : Colors.grey[600]!;



    final kycBusinessDataProvider = Provider.of<KycBusinessDataProvider>(context); // NEW: Access KycBusinessDataProvider
    final kycData = kycBusinessDataProvider.kycBusinessData; // Get the KYC data

    return Scaffold(
      appBar: CustomAppBar( // Integrated CustomAppBar
        title: "My Account", // Set the title
        showBackButton: true, // Show back button
        showMenuButton: false, // Do NOT show menu button (drawer icon)
        // scaffoldKey is not needed here as there's no drawer
        isMyOrderActive: false, // Not active
        isWishlistActive: false, // Not active
        isNotiActive: false, // Not active
        // showWhatsAppIcon is false by default, matching original behavior
      ),
      body: Container( // Added Container for the gradient background
        height: double.infinity,
        width: double.infinity,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [gradientStartColor, gradientEndColor], // Consistent theme
          ),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Padding(
                  padding: const EdgeInsets.only(top: 24, bottom: 8),
                  child: Stack(
                    children: [
                      DottedBorder(
                        borderType: BorderType.Circle,
                        color: dottedBorderColor, // Apply theme color
                        strokeWidth: 2,
                        dashPattern: const [6, 3],
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(50),
                            // Use Consumer to listen for changes in KycImageProvider
                            // and display the image dynamically.
                            child: kycData?.shopImageBytes != null
                                ? Image.memory( // Use Image.memory for Uint8List display
                              kycData!.shopImageBytes!,
                              width: 100,
                              height: 100,
                              fit: BoxFit.cover,
                            )
                                : Image.asset(
                              'assets/profile.png', // Fallback to default profile image if no image is uploaded
                              width: 100,
                              height: 100,
                              fit: BoxFit.cover,
                              color: isDarkMode ? Colors.white70 : null, // Adjust profile icon color for dark mode
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        right: 1,
                        bottom: 0,
                        child: ElevatedButton.icon(
                          onPressed: () {
                            // Show the VerificationWarningPopup when the edit button is pressed
                            VerificationPopupHelper.show(
                              context,
                              onProceed: () {
                                Navigator.of(context).pop(); // Dismiss the popup
                                // Navigate to KYC edit page (kyc.dart)
                                Navigator.push(context, MaterialPageRoute(builder: (context) => kyc()));
                              },
                              onCancel: () {
                                Navigator.of(context).pop(); // Dismiss the popup
                                // Optional: Show a message if cancelled
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('KYC update cancelled.', style: GoogleFonts.poppins())),
                                );
                              },
                            );
                          },
                          icon: const Icon(
                            Icons.edit,
                            color: Colors.white,
                            size: 16,
                          ),
                          label: const SizedBox.shrink(), // Use SizedBox.shrink() to provide an empty widget
                          style: ElevatedButton.styleFrom(
                            backgroundColor: orange, // Ensure 'orange' is defined (e.g., const Color(0xff39C048))
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20),
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("Primary Details",
                        style: GoogleFonts.poppins(
                            color: orange, // Always orange
                            fontSize: 18,
                            fontWeight: FontWeight.bold)),
                    const SizedBox(height: 16),
                    _buildIconTextRow(Icons.person_outline, "Full Name", kycData?.fullName ?? "N/A", textColor, subtitleColor), // Pass theme colors
                    _buildIconTextRow(Icons.email_outlined, "Mail Id", kycData?.mailId ?? "N/A", textColor, subtitleColor), // Pass theme colors
                    _buildIconTextRow(CupertinoIcons.phone_circle, "WhatsApp Number", kycData?.whatsAppNumber ?? "N/A", textColor, subtitleColor), // Pass theme colors
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("Business Details",
                        style: GoogleFonts.poppins(
                            color: orange, // Always orange
                            fontSize: 18,
                            fontWeight: FontWeight.bold)),
                    const SizedBox(height: 16),
                    _buildBusinessDetail("Business Name", kycData?.businessName ?? "N/A", textColor, subtitleColor, businessDetailCheckColor), // Pass theme colors
                    _buildBusinessDetail("GSTIN", kycData?.gstin ?? "N/A", textColor, subtitleColor, businessDetailCheckColor), // Pass theme colors
                    _buildBusinessDetail("Aadhaar Number (Owner)", kycData?.aadhaarNumber ?? "N/A", textColor, subtitleColor, businessDetailCheckColor), // Pass theme colors
                    _buildBusinessDetail("PAN Number", kycData?.panNumber ?? "N/A", textColor, subtitleColor, businessDetailCheckColor), // Pass theme colors
                    _buildBusinessDetail("Nature Of Core Business", kycData?.natureOfBusiness ?? "N/A", textColor, subtitleColor, businessDetailCheckColor), // Pass theme colors
                    _buildBusinessDetail("Business Contact Number", kycData?.businessContactNumber ?? "N/A", textColor, subtitleColor, businessDetailCheckColor), // Pass theme colors
                    // NEW: Conditionally display Business Address
                    if (kycData?.businessAddress != null && kycData!.businessAddress!.isNotEmpty)
                      _buildBusinessDetail("Business Address", kycData.businessAddress!, textColor, subtitleColor, businessDetailCheckColor), // Pass theme colors
                  ],
                ),
              ),

              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  /// Helper method to build a row with an icon, label, and value for primary details.
  Widget _buildIconTextRow(IconData icon, String label, String value, Color textColor, Color subtitleColor) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: subtitleColor), // Apply subtitleColor
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: GoogleFonts.poppins(
                      color: subtitleColor, fontSize: 14)), // Apply subtitleColor
              Text(value,
                  style: GoogleFonts.poppins(
                      color: textColor, // Apply textColor
                      fontSize: 16,
                      fontWeight: FontWeight.w500)),
            ],
          ),
        ],
      ),
    );
  }

  /// Helper method to build a row for business details with a checkmark.
  Widget _buildBusinessDetail(String title, String value, Color textColor, Color subtitleColor, Color checkColor) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.check_circle, size: 20, color: checkColor), // Apply checkColor
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: GoogleFonts.poppins(
                        color: subtitleColor, fontSize: 14)), // Apply subtitleColor
                Text(value,
                    style: GoogleFonts.poppins(
                        color: textColor, // Apply textColor
                        fontSize: 16,
                        fontWeight: FontWeight.w500)),
              ],
            ),
          ),
        ],
      ),
    );
  }


}
