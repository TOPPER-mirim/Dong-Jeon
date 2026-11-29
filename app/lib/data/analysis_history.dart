import '../api/analysis_result.dart';

/// 분석이 끝난 결과를 기록에 남기는 함수
typedef SaveAnalysisRecord = Future<void> Function(AnalysisResult result);

/// 분석 화면이 결과를 받으면 한 번 불러요.
///
/// 아직 아무것도 저장하지 않아요. 기기 저장은 T24에서 여기에 구현해요.
Future<void> saveAnalysisRecord(AnalysisResult result) async {}
