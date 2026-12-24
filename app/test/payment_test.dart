import 'package:flutter_test/flutter_test.dart';
import 'package:satark/satark/models.dart';

void main() {
  test('UPI amount formatting never changes the routing or recipient', () {
    final first = PaymentDetails.parse(
      'upi://pay?pa=merchant@okaxis&pn=Tea&am=50',
    );
    final second = PaymentDetails.parse(
      'upi://pay?pa=merchant@okaxis&pn=Tea&am=50.00',
    );
    expect(first.amount, second.amount);
    expect(first.vpa, second.vpa);
  });
  test('Display names are percent-decoded exactly once', () {
    expect(
      PaymentDetails.parse('upi://pay?pa=merchant@okaxis&pn=Discount%25&am=50')
          .name,
      'Discount%',
    );
  });
  test('Invalid and ambiguous payment inputs never receive a result', () {
    for (final value in [
      'hello',
      'https://evil.example/pay?pa=a@bank',
      'upi://pay?pn=Name',
      'upi://pay?pa=merchant@okaxis&am=0',
      'upi://pay?pa=merchant@okaxis&am=-1',
      'upi://pay?pa=merchant@okaxis&am=NaN',
      'upi://pay?pa=merchant@okaxis&am=Infinity',
      'upi://pay?pa=merchant@okaxis&am=1.001',
      'upi://pay?pa=merchant@okaxis&pa=other@bank',
      'upi://pay?pa=merchant@okaxis&cu=USD',
    ]) {
      expect(
        () => PaymentDetails.parse(value),
        throwsFormatException,
        reason: value,
      );
    }
  });
  test('A refund lure is detected even without a fixed amount', () {
    expect(
      PaymentDetails.parse('upi://pay?pa=merchant@okaxis&tn=receive%20cashback')
          .receiveLure,
      isTrue,
    );
  });
}
