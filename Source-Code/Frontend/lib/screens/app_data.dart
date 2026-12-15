import 'package:flutter/material.dart';

class AppData extends ChangeNotifier {
  AppData._();

  static final AppData instance = AppData._();

  // ============================================================
  // USER
  // ============================================================

  String userName = 'Haitham';
  String userEmail = 'haitham@example.com';
  int userPoints = 1250;

  // ============================================================
  // PARTNERS
  // ============================================================

  final List<Map<String, dynamic>> partners = [
    {
      'business': 'Al-Rashid Furniture',
      'contact': 'Khalid Al-Rashid',
      'email': 'k@alrashid.sa',
      'phone': '+966 50 123 4567',
      'area': 'Riyadh',
      'address': 'Riyadh, Saudi Arabia',
      'capacity': '10 items per day',
      'condition': 'Fair',
      'categories': 'Sofas, Chairs, Tables, Cabinets, Other',
      'status': 'Approved',
    },
  ];

  // ============================================================
  // PARTNER APPLICATIONS
  // ============================================================

  final List<Map<String, dynamic>> partnerApplications = [
    {
      'business': 'Green Home Recycling',
      'contact': 'Fahad Al-Harbi',
      'email': 'fahad@greenhome.sa',
      'phone': '+966 50 456 7890',
      'area': 'North Riyadh',
      'address': 'Al Nakheel, Riyadh',
      'capacity': '15 items per week',
      'condition': 'Fair',
      'categories': 'Sofas, Chairs, Tables',
      'status': 'Pending',
    },
    {
      'business': 'Reuse Furniture Co.',
      'contact': 'Sara Al-Qahtani',
      'email': 'sara@reuse.sa',
      'phone': '+966 55 222 1144',
      'area': 'Central Riyadh',
      'address': 'Al Malaz, Riyadh',
      'capacity': '20 items per week',
      'condition': 'Good',
      'categories': 'Beds, Cabinets, Tables',
      'status': 'Pending',
    },
  ];

  // ============================================================
  // SUBMISSIONS
  // ============================================================

  final List<Map<String, dynamic>> submissions = [
    {
      'id': 1,
      'title': '3-Seater Sofa',
      'type': 'Sofa',
      'user': 'Haitham',
      'condition': 'Excellent',
      'score': '89 / 100',
      'reward': '120 – 160 pts',
      'rewardPoints': 150,
      'location': 'Al Malaz · 5.1 km away',
      'address': 'Block 12, Al Malaz, Riyadh',
      'status': 'Awaiting Pickup',
      'partner': 'Al-Rashid Furniture',
      'rewardGiven': false,
    },
    {
      'id': 2,
      'title': 'Office Desk',
      'type': 'Desk',
      'user': 'Noura Ahmed',
      'condition': 'Good',
      'score': '76 / 100',
      'reward': '55 – 80 pts',
      'rewardPoints': 70,
      'location': 'Al Sulaimaniyah · 7.3 km away',
      'address': '4th Floor, Building A, Al Sulaimaniyah',
      'status': 'Awaiting Pickup',
      'partner': 'Al-Rashid Furniture',
      'rewardGiven': false,
    },
    {
      'id': 3,
      'title': 'Wooden Wardrobe',
      'type': 'Wardrobe',
      'user': 'Abdullah Ali',
      'condition': 'Good',
      'score': '80 / 100',
      'reward': '150 – 190 pts',
      'rewardPoints': 180,
      'location': 'Riyadh',
      'address': 'Riyadh',
      'status': 'Collected',
      'partner': 'Al-Rashid Furniture',
      'rewardGiven': true,
    },
    {
      'id': 4,
      'title': 'Wooden Dining Chair',
      'type': 'Chair',
      'user': 'Haitham',
      'condition': 'Good',
      'score': '72 / 100',
      'reward': '60 – 90 pts',
      'rewardPoints': 80,
      'location': 'Al Olaya · 3.2 km away',
      'address': 'Al Olaya, Riyadh',
      'status': 'Available',
      'partner': '',
      'rewardGiven': false,
    },
    {
      'id': 5,
      'title': 'Bookshelf (6-tier)',
      'type': 'Shelving',
      'user': 'Haitham',
      'condition': 'Fair',
      'score': '51 / 100',
      'reward': '40 – 65 pts',
      'rewardPoints': 55,
      'location': 'Al Nakheel · 11.4 km away',
      'address': 'Al Nakheel, Riyadh',
      'status': 'Available',
      'partner': '',
      'rewardGiven': false,
    },
  ];

  // ============================================================
  // USERS
  // ============================================================

  final List<Map<String, dynamic>> users = [
    {
      'name': 'Haitham',
      'email': 'haitham@example.com',
      'points': 1250,
      'items': 2,
      'status': 'Active',
    },
    {
      'name': 'Noura Ahmed',
      'email': 'noura@example.com',
      'points': 850,
      'items': 1,
      'status': 'Active',
    },
    {
      'name': 'Abdullah Ali',
      'email': 'abdullah@example.com',
      'points': 420,
      'items': 1,
      'status': 'Active',
    },
  ];

  // ============================================================
  // COLLECTION HISTORY
  // ============================================================

  final List<Map<String, dynamic>> collectionHistory = [
    {
      'title': 'Wooden Wardrobe',
      'user': 'Abdullah Ali',
      'partner': 'Al-Rashid Furniture',
      'date': 'Sep 25, 2026',
      'status': 'Collected',
      'payment': 'SAR 180',
      'condition': 'Good',
      'location': 'Riyadh',
    },
  ];

  // ============================================================
  // GETTERS
  // ============================================================

  int get pendingApplications {
    return partnerApplications
        .where((application) => application['status'] == 'Pending')
        .length;
  }

  int get activePartners {
    return partners.where((partner) => partner['status'] == 'Approved').length;
  }

  List<Map<String, dynamic>> get availableMatches {
    return submissions
        .where((submission) => submission['status'] == 'Available')
        .toList();
  }

  List<Map<String, dynamic>> get awaitingPickup {
    return submissions
        .where((submission) => submission['status'] == 'Awaiting Pickup')
        .toList();
  }

  List<Map<String, dynamic>> get collectedItems {
    return submissions
        .where((submission) => submission['status'] == 'Collected')
        .toList();
  }

  // ============================================================
  // ADMIN - APPROVE PARTNER
  // ============================================================

  void approvePartner(Map<String, dynamic> application) {
    application['status'] = 'Approved';

    final alreadyExists = partners.any(
      (partner) => partner['email'] == application['email'],
    );

    if (!alreadyExists) {
      partners.add(Map<String, dynamic>.from(application));
    }

    notifyListeners();
  }

  // ============================================================
  // ADMIN - REJECT PARTNER
  // ============================================================

  void rejectPartner(Map<String, dynamic> application) {
    application['status'] = 'Rejected';

    notifyListeners();
  }

  // ============================================================
  // PARTNER - ACCEPT ITEM
  // ============================================================

  void acceptSubmission(Map<String, dynamic> submission) {
    submission['status'] = 'Awaiting Pickup';
    submission['partner'] = 'Al-Rashid Furniture';

    notifyListeners();
  }

  // ============================================================
  // PARTNER - DECLINE ITEM
  // ============================================================

  void declineSubmission(Map<String, dynamic> submission) {
    submission['status'] = 'Declined';
    submission['partner'] = 'Al-Rashid Furniture';

    collectionHistory.insert(0, {
      'title': submission['title'],
      'user': submission['user'],
      'partner': 'Al-Rashid Furniture',
      'date': 'Oct 8, 2026',
      'status': 'Declined',
      'payment': '',
      'condition': submission['condition'],
      'location': submission['location'],
    });

    notifyListeners();
  }

  // ============================================================
  // PARTNER - MARK AS COLLECTED
  // ============================================================

  void markAsCollected(Map<String, dynamic> submission) {
    submission['status'] = 'Collected';

    final alreadyInHistory = collectionHistory.any(
      (item) =>
          item['title'] == submission['title'] && item['status'] == 'Collected',
    );

    if (!alreadyInHistory) {
      collectionHistory.insert(0, {
        'title': submission['title'],
        'user': submission['user'],
        'partner': submission['partner'],
        'date': 'Oct 8, 2026',
        'status': 'Collected',
        'payment': 'Pending',
        'condition': submission['condition'],
        'location': submission['location'],
      });
    }

    // Give points to the user only once.
    if (submission['user'] == userName && submission['rewardGiven'] == false) {
      final int rewardPoints = submission['rewardPoints'] ?? 0;

      userPoints += rewardPoints;
      submission['rewardGiven'] = true;

      final userIndex = users.indexWhere((user) => user['email'] == userEmail);

      if (userIndex != -1) {
        users[userIndex]['points'] = userPoints;
      }
    }

    notifyListeners();
  }

  // ============================================================
  // USER - ADD NEW SUBMISSION
  // ============================================================

  void addSubmission({
    required String title,
    required String type,
    required String condition,
    required String score,
    required String reward,
    required int rewardPoints,
    required String address,
  }) {
    submissions.insert(0, {
      'id': DateTime.now().millisecondsSinceEpoch,
      'title': title,
      'type': type,
      'user': userName,
      'condition': condition,
      'score': score,
      'reward': reward,
      'rewardPoints': rewardPoints,
      'location': address,
      'address': address,
      'status': 'Available',
      'partner': '',
      'rewardGiven': false,
    });

    final userIndex = users.indexWhere((user) => user['email'] == userEmail);

    if (userIndex != -1) {
      users[userIndex]['items'] = (users[userIndex]['items'] ?? 0) + 1;
    }

    notifyListeners();
  }

  // ============================================================
  // PARTNER - REGISTER
  // ============================================================

  void submitPartnerApplication({
    required String business,
    required String contact,
    required String email,
    required String phone,
    required String area,
    required String address,
    required String capacity,
    required String condition,
    required String categories,
  }) {
    partnerApplications.insert(0, {
      'business': business,
      'contact': contact,
      'email': email,
      'phone': phone,
      'area': area,
      'address': address,
      'capacity': capacity,
      'condition': condition,
      'categories': categories,
      'status': 'Pending',
    });

    notifyListeners();
  }
}
