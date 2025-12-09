import 'package:cloud_firestore/cloud_firestore.dart';

class TicketDetails {
  final DateTime assignedAt;
  final String deck;
  final bool isActivated;
  final String row;
  final String seat;
  final String section;
  final String ticketType; // 'student' or 'guest'

  TicketDetails({
    required this.assignedAt,
    required this.deck,
    required this.isActivated,
    required this.row,
    required this.seat,
    required this.section,
    required this.ticketType,
  });

  factory TicketDetails.fromMap(Map<String, dynamic> data, String type) {
    return TicketDetails(
      assignedAt: (data['assignedAt'] as Timestamp).toDate(),
      deck: data['deck'] as String? ?? '',
      isActivated: data['isActivated'] as bool? ?? false,
      row: data['row'] as String? ?? '',
      seat: data['seat'] as String? ?? '',
      section: data['section'] as String? ?? '',
      ticketType: type,
    );
  }
}