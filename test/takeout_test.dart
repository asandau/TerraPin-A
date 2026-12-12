import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrapin/pins/takeout.dart';

void main() {
  test('csv, saved places, and kml become rows', () {
    final csv = utf8.encode(
      'Title,Note,URL,Comment\n'
      'Cafe,window,https://www.google.com/maps/place/Cafe+Name,hi\n',
    );
    final saved = utf8.encode(
      jsonEncode({
              'features': [
                {
                  'type': 'Feature',
                  'geometry': {
                    'type': 'Point',
                    'coordinates': [13.4, 52.5],
                  },
                  'properties': {
                    'location': {'name': 'Park'},
                    'google_maps_url': 'https://maps.google.com/?q=Park',
                  },
                },
                {
                  'type': 'Feature',
                  'geometry': {
                    'type': 'Point',
                    'coordinates': [0, 0],
                  },
                  'properties': {'Title': 'Null island'},
                },
              ],
      }),
    );
    final kml = utf8.encode(
      '<Document><name>Sunday</name>'
      '<Placemark><name>Temple</name>'
      '<Point><coordinates>98.98,18.79,0</coordinates></Point>'
      '</Placemark></Document>',
    );
    final archive = Archive()
      ..addFile(ArchiveFile('Want to go.csv', csv.length, csv))
      ..addFile(ArchiveFile('Saved Places.json', saved.length, saved))
      ..addFile(ArchiveFile('My Map.kml', kml.length, kml));

    final rows = readTakeoutZip(ZipEncoder().encode(archive));
    expect(rows.map((row) => row.name), ['Cafe', 'Park', 'Null island', 'Temple']);
    expect(rows[0].listName, 'Want to go');
    expect(rows[0].note, 'window');
    expect(rows[0].mapsUrl, contains('Cafe'));
    expect(rows[1].listName, isNull);
    expect(rows[1].latitude, 52.5);
    expect(rows[2].latitude, isNull);
    expect(rows[2].mapsUrl, startsWith('takeout://'));
    expect(rows[3].listName, 'Sunday');
    expect(rows[3].latitude, 18.79);
    expect(rows[3].longitude, 98.98);
  });

  test('the same maps url is the match key', () async {
    final rows = await enrichTakeoutRows(
      readTakeoutFiles([
        TakeoutFile(
          name: 'Saved.csv',
          bytes: utf8.encode(
            'Title,Note,URL\nCafe,keep,"https://www.google.com/maps/place/Cafe+Name/@1,2,17z/data=!3d1.5!4d2.5"\n',
          ),
        ),
      ]),
      follow: (_) async => null,
    );
    expect(rows.single.mapsUrl, contains('Cafe+Name'));
    expect(rows.single.latitude, 1.5);
    expect(rows.single.longitude, 2.5);
    expect(rows.single.note, 'keep');
    expect(rows.single.listName, 'Saved');
  });
}
