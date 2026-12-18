import 'package:flutter/material.dart';

Color priorityColor(String? priority) {
  switch (priority) {
    case 'High':
      return const Color(0xFFE63946);
    case 'Medium':
      return const Color(0xFFF4A261);
    case 'Low':
    default:
      return const Color(0xFF2A9D8F);
  }
}

Color statusColor(String? status) {
  switch (status) {
    case 'Open':
      return const Color(0xFFE63946);
    case 'InProgress':
      return const Color(0xFFF4A261);
    case 'Resolved':
      return const Color(0xFF2A9D8F);
    default:
      return Colors.grey;
  }
}
