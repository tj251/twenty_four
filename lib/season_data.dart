import 'package:flutter/material.dart';

class SeasonColors {
  final Color background;
  final Color light;
  final Color main;
  final Color dark;

  const SeasonColors(
    this.background,
    this.light,
    this.main,
    this.dark,
  );

  static SeasonColors current() {
    switch (seasonOf(DateTime.now())) {
      case '봄':
        return const SeasonColors(
          Color(0xFFFFF5F7),
          Color(0xFFF8DEE8),
          Color(0xFFE6A1BA),
          Color(0xFFA34E70),
        );

      case '여름':
        return const SeasonColors(
          Color(0xFFF2F7EF),
          Color(0xFFD1E5CC),
          Color(0xFF75A779),
          Color(0xFF3E6948),
        );

      case '가을':
        return const SeasonColors(
          Color(0xFFFAF4EE),
          Color(0xFFE9D5BF),
          Color(0xFFBC916D),
          Color(0xFF79543A),
        );

      default:
        return const SeasonColors(
          Color(0xFFF1F7FC),
          Color(0xFFD8E9F6),
          Color(0xFF88B5DA),
          Color(0xFF406D94),
        );
    }
  }
}

String seasonOf(DateTime date) {
  final month = date.month;

  if (month >= 3 && month <= 5) return '봄';
  if (month >= 6 && month <= 8) return '여름';
  if (month >= 9 && month <= 11) return '가을';

  return '겨울';
}

class TermDetail {
  final String hanja;
  final String season;
  final String description;
  final List<String> missions;

  const TermDetail(
    this.hanja,
    this.season,
    this.description,
    this.missions,
  );
}

const termDetails = <String, TermDetail>{
  '입춘': TermDetail('立春', '봄',
    '봄의 시작을 알리는 절기.',
    ['봄맞이 계획 세우기', '새로운 목표 기록하기']),

  '우수': TermDetail('雨水', '봄',
    '눈이 녹고 비가 내리기 시작한다는 절기.',
    ['봄의 변화 관찰하기', '따뜻한 산책 즐기기']),

  '경칩': TermDetail('驚蟄', '봄',
    '겨울잠을 자던 생명들이 깨어난다는 절기.',
    ['봄꽃 찾아보기', '자연의 변화 기록하기']),

  '춘분': TermDetail('春分', '봄',
    '낮과 밤의 길이가 비슷해지는 절기.',
    ['해가 지는 풍경 감상하기', '하루의 균형 돌아보기']),

  '청명': TermDetail('淸明', '봄',
    '하늘이 맑고 날씨가 따뜻해진다는 절기.',
    ['맑은 하늘 바라보기', '공원 산책하기']),

  '곡우': TermDetail('穀雨', '봄',
    '곡식을 자라게 하는 봄비가 내린다는 절기.',
    ['식물 돌보기', '봄의 마지막 모습 기록하기']),

  '입하': TermDetail('立夏', '여름',
    '여름의 시작을 알리는 절기.',
    ['여름맞이 준비하기', '여름 계획 세우기']),

  '소만': TermDetail('小滿', '여름',
    '초목이 성장하고 생기가 가득해지는 절기.',
    ['초록빛 풍경 감상하기', '계절 음식 즐기기']),

  '망종': TermDetail('芒種', '여름',
    '곡식을 심기에 알맞다는 절기.',
    ['식물이나 꽃 관찰하기', '새로운 습관 시작하기']),

  '하지': TermDetail('夏至', '여름',
    '일 년 중 낮의 길이가 가장 긴 절기.',
    ['저녁 산책하기', '긴 하루 기록하기']),

  '소서': TermDetail('小暑', '여름',
    '본격적인 더위가 시작된다는 절기.',
    ['시원한 음료 마시기', '여름 준비물 확인하기']),

  '대서': TermDetail('大暑', '여름',
    '큰 더위를 의미하는 여름의 절기.',
    ['시원한 실내에서 휴식하기', '여름 추억 기록하기']),

  '입추': TermDetail('立秋', '가을',
    '가을의 시작을 알리는 절기.',
    ['가을 계획 세우기', '계절의 변화 찾아보기']),

  '처서': TermDetail('處暑', '가을',
    '더위가 점차 물러간다는 절기.',
    ['저녁 바람 느끼기', '여름 추억 돌아보기']),

  '백로': TermDetail('白露', '가을',
    '풀잎에 하얀 이슬이 맺힌다는 절기.',
    ['아침 풍경 감상하기', '가을의 모습 기록하기']),

  '추분': TermDetail('秋分', '가을',
    '낮과 밤의 길이가 비슷해지는 가을 절기.',
    ['해 질 녘 산책하기', '최근의 일상 돌아보기']),

  '한로': TermDetail('寒露', '가을',
    '차가운 이슬이 맺힌다는 절기.',
    ['따뜻한 음식 먹기', '가을 하늘 바라보기']),

  '상강': TermDetail('霜降', '가을',
    '서리가 내리기 시작한다는 절기.',
    ['단풍 감상하기', '가을의 마지막 모습 기록하기']),

  '입동': TermDetail('立冬', '겨울',
    '겨울의 시작을 알리는 절기.',
    ['겨울옷 준비하기', '겨울 계획 세우기']),

  '소설': TermDetail('小雪', '겨울',
    '작은 눈이 내린다는 뜻을 가진 절기.',
    ['겨울 풍경 감상하기', '따뜻한 음식 먹기']),

  '대설': TermDetail('大雪', '겨울',
    '큰 눈이 내린다는 뜻을 가진 절기.',
    ['겨울 풍경 사진 남기기', '따뜻한 차 마시기']),

  '동지': TermDetail('冬至', '겨울',
    '일 년 중 밤의 길이가 가장 긴 절기.',
    ['팥죽 먹기', '한 해를 돌아보기']),

  '소한': TermDetail('小寒', '겨울',
    '작은 추위를 의미하는 절기.',
    ['따뜻하게 하루 보내기', '겨울 일기 작성하기']),

  '대한': TermDetail('大寒', '겨울',
    '큰 추위를 의미하는 겨울의 마지막 절기.',
    ['겨울 추억 정리하기', '다가올 봄 준비하기']),
};