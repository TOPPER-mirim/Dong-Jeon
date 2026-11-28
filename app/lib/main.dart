import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';

void main() {
  _registerFontLicenses();
  runApp(const DongjeonApp());
}

/// 앱에 넣은 글꼴의 라이선스를 Flutter 라이선스 목록에 등록해요.
void _registerFontLicenses() {
  LicenseRegistry.addLicense(() async* {
    for (final name in const ['Pretendard', 'JalnanGothic']) {
      final text = await rootBundle.loadString(
        'assets/fonts/LICENSE-$name.txt',
      );
      yield LicenseEntryWithLineBreaks([name], text);
    }
  });
}
