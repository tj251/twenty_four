import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

// 절기 데이터 모델
class SolarTerm {
  final String name;
  final DateTime date;

  const SolarTerm({
    required this.name,
    required this.date,
  });
}

class SolarTermApi {
  // 실행 명령어에서 인증키를 전달받음
  static const String serviceKey =
      String.fromEnvironment('DATA_GO_KR_KEY');

  // 월별 조회 결과 캐시
  static final Map<String, Future<List<SolarTerm>>> _cache = {};

  // 월별 절기 조회
  static Future<List<SolarTerm>> fetchMonth(
    int year,
    int month,
  ) async {
    final cacheKey = '$year-$month';

    if (_cache.containsKey(cacheKey)) {
      return _cache[cacheKey]!;
    }

    final request = _requestMonth(year, month);
    _cache[cacheKey] = request;

    try {
      return await request;
    } catch (e) {
      _cache.remove(cacheKey);
      rethrow;
    }
  }

  static Future<List<SolarTerm>> _requestMonth(
    int year,
    int month,
  ) async {
    if (serviceKey.isEmpty) {
      throw Exception('공공데이터 API 인증키가 설정되지 않았습니다.');
    }

    final uri = Uri.https(
      'apis.data.go.kr',
      '/B090041/openapi/service/SpcdeInfoService/get24DivisionsInfo',
      {
        'serviceKey': serviceKey,
        'solYear': year.toString(),
        'solMonth': month.toString().padLeft(2, '0'),
        'pageNo': '1',
        'numOfRows': '50',
      },
    );

    http.Response response;

    try {
      response = await http.get(uri).timeout(
        const Duration(seconds: 20),
      );
    } on TimeoutException {
      throw Exception('API 응답 시간이 초과되었습니다.');
    } on http.ClientException {
      throw Exception(
        'API 연결에 실패했습니다. 네트워크 또는 CORS 설정을 확인해주세요.',
      );
    }

    if (response.statusCode != 200) {
      throw Exception(
        'API 요청 실패: HTTP ${response.statusCode}',
      );
    }

    final String body = utf8.decode(response.bodyBytes);

    late XmlDocument document;

    try {
      document = XmlDocument.parse(body);
    } catch (_) {
      throw Exception('API 응답이 정상적인 XML 형식이 아닙니다.');
    }

    String? readElement(String name) {
      final elements = document.findAllElements(name);
      return elements.isEmpty
          ? null
          : elements.first.innerText.trim();
    }

    final resultCode = readElement('resultCode') ??
        readElement('returnReasonCode');

    if (resultCode != '00') {
      final resultMsg = readElement('resultMsg') ??
          readElement('returnAuthMsg') ??
          '알 수 없는 오류';

      throw Exception(
        'API 오류: $resultCode / $resultMsg',
      );
    }

    final List<SolarTerm> terms = [];

    for (final item in document.findAllElements('item')) {
      final name = item.getElement('dateName')?.innerText.trim();
      final date = item.getElement('locdate')?.innerText.trim();

      if (name == null ||
          date == null ||
          date.length != 8) {
        continue;
      }

      final parsedDate = DateTime(
        int.parse(date.substring(0, 4)),
        int.parse(date.substring(4, 6)),
        int.parse(date.substring(6, 8)),
      );

      terms.add(
        SolarTerm(
          name: name,
          date: parsedDate,
        ),
      );
    }

    terms.sort((a, b) => a.date.compareTo(b.date));

    return terms;
  }

  // 연도별 전체 절기 조회
  static Future<List<SolarTerm>> fetchYear(int year) async {
    final List<SolarTerm> terms = [];

    // 한 번에 3개월씩 요청
    for (int month = 1; month <= 12; month += 3) {
      final result = await Future.wait(
        List.generate(
          3,
          (i) => fetchMonth(year, month + i),
        ),
      );

      for (final monthTerms in result) {
        terms.addAll(monthTerms);
      }
    }

    terms.sort((a, b) => a.date.compareTo(b.date));

    return terms;
  }
}