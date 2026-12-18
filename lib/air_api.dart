import 'dart:convert';
import 'package:http/http.dart' as http;

const apiKey = String.fromEnvironment('AIR_KEY');

// CORS 오류가 나면 이 주소만 프록시 주소로 바꿉니다. (6단계)
const apiBase = 'https://apis.data.go.kr';

class Air {
  final String sido, station, time;
  final num? pm10, pm25, o3, khai;
  final int? grade;

  Air.fromJson(Map<String, dynamic> j)
      : sido = '${j['sidoName'] ?? ''}',
        station = '${j['stationName'] ?? ''}',
        time = '${j['dataTime'] ?? '-'}',
        // 점검 중이면 '-'나 null이 오므로 tryParse로 처리
        pm10 = num.tryParse('${j['pm10Value']}'),
        pm25 = num.tryParse('${j['pm25Value']}'),
        o3 = num.tryParse('${j['o3Value']}'),
        khai = num.tryParse('${j['khaiValue']}'),
        grade = int.tryParse('${j['khaiGrade']}');

  // '중구'처럼 여러 도시에 있는 이름을 구분하려고 시·도를 붙임
  String get id => '${sido}_$station'.replaceAll('/', '-');
}

Future<List<Air>> fetchAir() async {
  final uri = Uri.parse(
    '$apiBase/B552584/ArpltnInforInqireSvc/getCtprvnRltmMesureDnsty',
  ).replace(queryParameters: {
    'serviceKey': apiKey,
    'returnType': 'json',
    'numOfRows': '1000',
    'pageNo': '1',
    'sidoName': '전국',
    'ver': '1.0',
  });

  final res = await http.get(uri).timeout(const Duration(seconds: 20));
  final text = utf8.decode(res.bodyBytes);
  if (res.statusCode != 200) {
    throw Exception('API 오류 (${res.statusCode})');
  }

  dynamic json;
  try {
    json = jsonDecode(text);
  } on FormatException {
    throw Exception('인증키 또는 활용신청 승인 상태를 확인하세요.');
  }

  final header = json['response']?['header'];
  if (header?['resultCode'] != '00') {
    throw Exception('API 오류: ${header?['resultMsg'] ?? text}');
  }
  final items = json['response']['body']['items'] as List;
  return items
      .map((e) => Air.fromJson(Map<String, dynamic>.from(e as Map)))
      .toList();
}