// Enrolled people, saved on the phone in one JSON file. Only the 3 embeddings are kept, not the images.
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'model.dart' show Embedding;

class Person {
  final String name;
  final List<Embedding> embeddings; // the 3 enrolled signatures
  final DateTime enrolledAt;
  const Person(this.name, this.embeddings, this.enrolledAt);

  Map<String, dynamic> toJson() =>
      {'name': name, 'embeddings': embeddings, 'enrolled_at': enrolledAt.toIso8601String()};

  factory Person.fromJson(Map<String, dynamic> j) => Person(
        j['name'] as String,
        [for (final e in j['embeddings'] as List) [for (final v in e as List) (v as num).toDouble()]],
        DateTime.parse(j['enrolled_at'] as String),
      );
}

class PeopleStore {
  static Future<File> _file() async => File('${(await getApplicationDocumentsDirectory()).path}/people.json');

  static Future<List<Person>> load() async {
    final file = await _file();
    if (!await file.exists()) return [];
    final list = jsonDecode(await file.readAsString()) as List;
    return [for (final p in list) Person.fromJson(p as Map<String, dynamic>)];
  }

  static Future<void> save(List<Person> people) async {
    final file = await _file();
    final tmp = File('${file.path}.tmp'); // write then rename, so a crash cannot leave a half-written file
    await tmp.writeAsString(jsonEncode(people));
    await tmp.rename(file.path);
  }
}
