import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'calendar.dart';
import 'user_UI_page.dart';

class StudentIdScreen extends StatefulWidget {
  final String uid;
  final String displayName;
  final String email;
  final String photoURL;

  const StudentIdScreen({
    super.key,
    required this.uid,
    required this.displayName,
    required this.email,
    required this.photoURL,
  });

  @override
  State<StudentIdScreen> createState() => _StudentIdScreenState();
}

class _StudentIdScreenState extends State<StudentIdScreen> {
  final TextEditingController _studentIdController = TextEditingController();

  Future<void> _saveStudentId() async {
    final studentId = _studentIdController.text.trim();
    if (studentId.isEmpty) return;

    await FirebaseFirestore.instance.collection("users").doc(widget.uid).set({
      "uid": widget.uid,
      "displayName": widget.displayName,
      "email": widget.email,
      "photoURL": widget.photoURL,
      "studentId": studentId,
      "createdAt": FieldValue.serverTimestamp(),
    });

    // After saving, go to CalendarPage
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => UserUIPage(
          userType: "student",
          email: widget.email,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Enter Student ID")),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            TextField(
              controller: _studentIdController,
              decoration: const InputDecoration(
                labelText: "Student ID",
                border: OutlineInputBorder(),
              ),
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: _saveStudentId,
              child: const Text("Continue"),
            ),
          ],
        ),
      ),
    );
  }
}