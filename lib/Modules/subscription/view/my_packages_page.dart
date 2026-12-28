import 'package:Gixa/Modules/subscription/controller/subsciption_history_controller.dart';
import 'package:Gixa/Modules/subscription/model/subscription_history_model.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

class MyPackagesPage extends StatelessWidget {
  const MyPackagesPage({super.key});

  double _parseAmount(String value) {
    return double.tryParse(value.replaceAll(',', '').trim()) ?? 0;
  }

  String _formatAmount(num value) {
    if (value is int || value == value.roundToDouble()) {
      return value.toInt().toString();
    }

    return value.toStringAsFixed(2);
  }

  double _savedAmount(item) {
    final baseAmount = _parseAmount(item.baseAmount);
    final finalAmount = _parseAmount(item.finalAmount);

    final calculated = baseAmount - finalAmount;
    if (calculated > 0) {
      return calculated;
    }

    return _parseAmount(item.totalDiscountAmount);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final controller = Get.isRegistered<SubscriptionHistoryController>()
        ? Get.find<SubscriptionHistoryController>()
        : Get.put(SubscriptionHistoryController());

    if (!controller.isLoading.value &&
        controller.historyList.isEmpty &&
        controller.errorMessage.value.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        controller.ensureLoaded();
      });
    }

    final bgColor = isDark ? const Color(0xFF121212) : const Color(0xFFF6F7FB);

    final cardColor = isDark ? const Color(0xFF1E1E1E) : Colors.white;

    final subTextColor = isDark ? Colors.grey[400]! : Colors.grey[600]!;

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        title: const Text("My Packages"),
        centerTitle: true,
        elevation: 0,
        backgroundColor: bgColor,
        foregroundColor: isDark ? Colors.white : Colors.black,
      ),
      body: Obx(() {
        if (controller.isLoading.value) {
          return const Center(child: CircularProgressIndicator());
        }

        /// ALL PURCHASED (ACTIVE & EXPIRED) SUCCESS PLANS
        final purchasedPlans = controller.historyList
            .where(
              (item) => item.paymentStatus.trim().toUpperCase() == "SUCCESS",
            )
            .toList()
          ..sort((a, b) {
            final aActive = a.isActive && !a.isExpired;
            final bActive = b.isActive && !b.isExpired;
            if (aActive != bActive) return aActive ? -1 : 1;
            return b.createdAt.compareTo(a.createdAt);
          });

        if (purchasedPlans.isEmpty) {
          return const Center(
            child: Text(
              "No packages found",
              style: TextStyle(fontSize: 16),
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: purchasedPlans.length,
          itemBuilder: (context, index) {
            final item = purchasedPlans[index];
            final savedAmount = _savedAmount(item);
            final isExpired = item.isExpired || !item.isActive;
            final statusColor = isExpired ? Colors.redAccent : Colors.green;

            return Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(22),
                border: isExpired
                    ? Border.all(color: Colors.redAccent.withOpacity(0.25))
                    : null,
                boxShadow: [
                  if (!isDark)
                    BoxShadow(
                      color: Colors.black.withOpacity(0.05),
                      blurRadius: 15,
                      offset: const Offset(0, 8),
                    ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  /// PLAN NAME
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          item.plan.planName,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),

                      _statusChip(isExpired: isExpired),
                    ],
                  ),

                  const SizedBox(height: 14),

                  /// FINAL PRICE
                  Text(
                    "₹${item.finalAmount}",
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: statusColor,
                    ),
                  ),

                  const SizedBox(height: 4),

                  if (savedAmount > 0)
                    Row(
                      children: [
                        Text(
                          "₹${item.baseAmount}",
                          style: TextStyle(
                            fontSize: 14,
                            decoration: TextDecoration.lineThrough,
                            color: subTextColor,
                          ),
                        ),

                        const SizedBox(width: 8),

                        Text(
                          "Saved ₹${_formatAmount(savedAmount)}",
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Colors.green,
                          ),
                        ),
                      ],
                    ),
                  const SizedBox(height: 16),

                  /// VALIDITY
                  if (item.startDate != null && item.endDate != null)
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: statusColor.withOpacity(0.3),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _dateBox("Start", item.startDate!),

                          const Icon(Icons.arrow_forward_rounded, size: 18),

                          _dateBox(
                            isExpired ? "Expired On" : "Expiry",
                            item.endDate!,
                          ),
                        ],
                      ),
                    ),

                  const SizedBox(height: 16),

                  /// PAYMENT INFO
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withOpacity(0.04)
                          : Colors.grey.withOpacity(0.06),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      children: [
                        _infoRow(
                          "Payment Status",
                          item.paymentStatus,
                          subTextColor,
                        ),

                        _infoRow(
                          "Order ID",
                          item.razorpayOrderId ?? "-",
                          subTextColor,
                        ),

                        if ((item.razorpayPaymentId ?? '').isNotEmpty)
                          _infoRow(
                            "Payment ID",
                            item.razorpayPaymentId!,
                            subTextColor,
                          ),
                      ],
                    ),
                  ),

                  /// COURSES & SPECIALTIES INCLUDED WITH THE PLAN
                  if (item.coursesWithPlan.isNotEmpty ||
                      item.specialtiesWithPlan.isNotEmpty)
                    _includedSection(item),

                  /// PAID ADD-ONS
                  if (item.addons.isNotEmpty) ...[
                    _addonsSection(item, isDark, subTextColor),
                    _totalSection(item, subTextColor),
                  ],

                  const SizedBox(height: 12),

                  /// PURCHASE DATE
                  Text(
                    "Purchased on ${DateFormat("dd MMM yyyy").format(item.createdAt.toLocal())}",
                    style: TextStyle(fontSize: 12, color: subTextColor),
                  ),
                ],
              ),
            );
          },
        );
      }),
    );
  }

  /// STATUS CHIP (ACTIVE / EXPIRED)
  Widget _statusChip({required bool isExpired}) {
    final color = isExpired ? Colors.redAccent : Colors.green;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        isExpired ? "EXPIRED" : "ACTIVE",
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _includedSection(SubscriptionHistory item) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle("Included with plan"),
        for (final course in item.coursesWithPlan)
          _amountRow(
            course.name,
            course.isFree ? "Included" : "₹${course.amount}",
          ),
        for (final specialty in item.specialtiesWithPlan)
          _amountRow(
            _withCourse(specialty.courseName, specialty.name),
            specialty.isFree ? "Included" : "₹${specialty.amount}",
          ),
      ],
    );
  }

  Widget _addonsSection(
    SubscriptionHistory item,
    bool isDark,
    Color subTextColor,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle("Add-ons purchased"),
        for (final addon in item.addons)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withOpacity(0.04)
                  : Colors.grey.withOpacity(0.06),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  addon.isSpecialty
                      ? _withCourse(addon.courseName, "Add-on specialty")
                      : "Add-on course",
                  style: TextStyle(fontSize: 12, color: subTextColor),
                ),
                const SizedBox(height: 6),
                for (final addonItem in addon.items)
                  _amountRow(addonItem.name, "₹${addonItem.amount}"),
                const SizedBox(height: 4),
                if (addon.purchasedOn != null)
                  _infoRow(
                    "Purchased on",
                    DateFormat(
                      "dd MMM yyyy",
                    ).format(addon.purchasedOn!.toLocal()),
                    subTextColor,
                  ),
                if ((addon.razorpayOrderId ?? '').isNotEmpty)
                  _infoRow("Order ID", addon.razorpayOrderId!, subTextColor),
                if ((addon.razorpayPaymentId ?? '').isNotEmpty)
                  _infoRow(
                    "Payment ID",
                    addon.razorpayPaymentId!,
                    subTextColor,
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _totalSection(SubscriptionHistory item, Color subTextColor) {
    return Column(
      children: [
        const Divider(height: 20),
        _infoRow("Plan amount", "₹${item.finalAmount}", subTextColor),
        _infoRow("Add-ons", "₹${item.addonsTotal}", subTextColor),
        _amountRow("Total", "₹${item.grandTotal}", isBold: true),
      ],
    );
  }

  String _withCourse(String? courseName, String name) {
    return (courseName ?? '').isEmpty ? name : "$courseName - $name";
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Text(
        title,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
      ),
    );
  }

  Widget _amountRow(String label, String value, {bool isBold = false}) {
    final style = TextStyle(
      fontSize: isBold ? 16 : 14,
      fontWeight: isBold ? FontWeight.w700 : FontWeight.w500,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label, style: style)),
          const SizedBox(width: 12),
          Text(value, style: style),
        ],
      ),
    );
  }

  Widget _dateBox(String label, DateTime date) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),

        const SizedBox(height: 4),

        Text(
          DateFormat("dd MMM yyyy").format(date.toLocal()),
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }

  Widget _infoRow(String label, String value, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: 13, color: color)),

          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}
