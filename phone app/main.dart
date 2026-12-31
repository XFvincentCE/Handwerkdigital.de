import 'package:flutter/material.dart';

void main() {
  runApp(const MeinHandyApp());
}

class MeinHandyApp extends StatelessWidget {
  const MeinHandyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        // Die obere Leiste der App
        appBar: AppBar(
          title: const Text('Meine App'),
          backgroundColor: Colors.blue,
          foregroundColor: Colors.white,
        ),
        // Der Hauptinhalt des Bildschirms
        body: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Ein runder Icon-Platzhalter oben
              const Center(
                child: CircleAvatar(
                  radius: 50,
                  backgroundColor: Colors.blueAccent,
                  child: Icon(Icons.person, size: 50, color: Colors.white),
                ),
              ),
              const SizedBox(height: 30),
              
              // Ein Begrüßungstext
              const Text(
                'Willkommen zurück!',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              
              const Text(
                'Dies ist ein einfaches Handy-Layout, das komplett in Dart und Flutter geschrieben wurde.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 40),
              
              // Ein schöner Interaktions-Button
              ElevatedButton(
                onPressed: () {
                  // Hier kommt die Logik hin, wenn man klickt
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                ),
                child: const Text(
                  'Jetzt starten',
                  style: TextStyle(fontSize: 18, color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
