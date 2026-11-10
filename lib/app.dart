import 'package:flutter/material.dart';

class LocketNoteApp extends StatelessWidget {
  const LocketNoteApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      title: 'Locket Note',
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: Center(
          child: Text('Locket Note'),
        ),
      ),
    );
  }
}

