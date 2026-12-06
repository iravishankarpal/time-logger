import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:time_logger/main.dart';
import 'package:time_logger/services/log_service.dart';

void main() {
  testWidgets('TimeLoggerApp renders quick capture UI', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final logService = LogService();
    await logService.init(initFirebase: false);

    await tester.pumpWidget(TimeLoggerApp(logService: logService));
    await tester.pump();

    expect(find.text('Time Logger'), findsOneWidget);
    expect(find.text('10-Second Capture'), findsOneWidget);
    expect(find.text('Save Log Now'), findsOneWidget);
  });
}
