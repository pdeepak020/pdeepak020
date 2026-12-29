/// Hindi for messages the server writes in English.
const _titles = {
  'Order request sent': 'ऑर्डर अनुरोध भेजा गया',
  'All shops confirmed': 'सभी दुकानों ने पुष्टि की',
  'Payment recorded': 'भुगतान दर्ज हुआ',
  'Payment received': 'भुगतान मिल गया',
  'Order cancelled': 'ऑर्डर रद्द हुआ',
  "A shop couldn't fulfill the order": 'एक दुकान ऑर्डर पूरा नहीं कर सकी',
  'Rider assigned': 'राइडर मिल गया',
  'Order delivered': 'ऑर्डर डिलीवर हुआ',
  'Order update': 'ऑर्डर की जानकारी',
  'Order running late': 'ऑर्डर में देर हो रही है',
  'Replacement offered': 'दुकान ने बदले में सामान बताया',
  'Price reply': 'दाम का जवाब आया',
  'Help request answered': 'आपकी शिकायत का जवाब',
  'You earned a coupon': 'आपको कूपन मिला',
  'New order': 'नया ऑर्डर',
  'Order paid': 'ऑर्डर का भुगतान हो गया',
  'Order is late': 'ऑर्डर में देर हो रही है',
  'Order cancelled by customer': 'ग्राहक ने ऑर्डर रद्द किया',
  'Replacement answered': 'ग्राहक ने जवाब दिया',
  'Price needed': 'ग्राहक ने दाम पूछा',
  'Product hidden': 'सामान छिपा दिया गया',
  'Product allowed again': 'सामान फिर से दिखेगा',
  'Ready for pickup': 'पिकअप के लिए तैयार',
  'New delivery': 'नई डिलीवरी',
  'Delivery moved': 'डिलीवरी दूसरे राइडर को दी गई',
  'Delivery cancelled': 'डिलीवरी रद्द',
  'New help request': 'नई शिकायत',
  'Refund needed': 'रिफंड करना है',
};

const _bodies = {
  'Your shops are checking availability. No online payment has been taken.':
      'दुकानें सामान जाँच रही हैं। ऑनलाइन भुगतान नहीं लिया गया है।',
  'Every shop confirmed availability. You can now complete development-mode payment.':
      'सभी दुकानों ने पुष्टि की। अब डेवलपमेंट मोड का भुगतान दर्ज करें।',
  'Your order is confirmed. Payment is due on delivery.':
      'ऑर्डर पक्का है। डिलीवरी पर भुगतान करें।',
  'Development mode only: no money was charged. Your shops can now prepare the order.': 'केवल डेवलपमेंट मोड: कोई पैसा नहीं लिया गया। दुकानें अब ऑर्डर तैयार करेंगी।',
  'The split order was cancelled. No online payment was taken and confirmed stock was restored.':
      'पूरा ऑर्डर रद्द हुआ। ऑनलाइन भुगतान नहीं लिया गया।',
  'The order was cancelled and confirmed stock was restored.':
      'ऑर्डर रद्द हो गया।',
  'Everything in your order has arrived. You can now rate your shops.':
      'आपका पूरा ऑर्डर आ गया है। अब दुकानों को रेटिंग दे सकते हैं।',
  'Your shops can now prepare the order.': 'दुकानें अब ऑर्डर तैयार करेंगी।',
};

// Order numbers, shop names and item names stay as they are.
final _patterns = <(RegExp, String Function(Match))>[
  (
    RegExp(r'^(.+) can supply (.+)\. Open price requests'),
    (m) => '${m[1]} के पास ${m[2]} है। “पूछे हुए दाम” खोलकर कार्ट में जोड़ें।',
  ),
  (
    RegExp(r'^(.+) does not have (.+) right now\.$'),
    (m) => '${m[1]} के पास अभी ${m[2]} नहीं है।',
  ),
  (
    RegExp(r'^(.+) needs more time to pack\.'),
    (m) => '${m[1]} को पैक करने में और समय लगेगा। डिलीवरी का समय बदल दिया है।',
  ),
  (
    RegExp(r'^(.+): (.+) instead of (.+)\. Open the order to answer\.$'),
    (m) => '${m[1]}: ${m[3]} की जगह ${m[2]}। जवाब देने के लिए ऑर्डर खोलें।',
  ),
  (
    RegExp(r'^Order #(\d+) is waiting for your confirmation\.$'),
    (m) => 'ऑर्डर #${m[1]} आपकी हाँ का इंतज़ार कर रहा है।',
  ),
  (
    RegExp(r'^Order #(\d+) is paid\.'),
    (m) => 'ऑर्डर #${m[1]} का भुगतान हो गया। पैक करना शुरू करें।',
  ),
  (
    RegExp(r'^Order #(\d+) should have been packed'),
    (m) => 'ऑर्डर #${m[1]} अब तक पैक हो जाना चाहिए था। जल्दी पैक करें।',
  ),
  (
    RegExp(r'^Order #(\d+) was cancelled\.'),
    (m) => 'ऑर्डर #${m[1]} रद्द हुआ। रोका हुआ स्टॉक वापस जुड़ गया।',
  ),
  (
    RegExp(r'^Order #(\d+) from (.+) was cancelled\.$'),
    (m) => '${m[2]} का ऑर्डर #${m[1]} रद्द हुआ।',
  ),
  (
    RegExp(r'^Order #(\d+) is packed at (.+)\.$'),
    (m) => 'ऑर्डर #${m[1]} ${m[2]} पर पैक है।',
  ),
  (
    RegExp(r'^Order #(\d+) was assigned to you\.$'),
    (m) => 'ऑर्डर #${m[1]} आपको दिया गया है।',
  ),
  (
    RegExp(r'^Order #(\d+) was given to another rider\.$'),
    (m) => 'ऑर्डर #${m[1]} दूसरे राइडर को दिया गया।',
  ),
  (
    RegExp(r'^Order #(\d+) was paid after cancellation\.$'),
    (m) => 'ऑर्डर #${m[1]} रद्द होने के बाद भुगतान आया।',
  ),
  (
    RegExp(r'^A customer asked for (\d+) item'),
    (m) => 'ग्राहक ने ${m[1]} सामान का दाम पूछा है। दाम भेजें।',
  ),
  (
    RegExp(r'^Your friend received their first order\. Use (\w+)'),
    (m) => 'आपके दोस्त का पहला ऑर्डर पहुँच गया। अगले ऑर्डर पर ${m[1]} लगाएँ।',
  ),
  (
    RegExp(r'^(.+): a rider will collect your items\.$'),
    (m) => '${m[1]}: राइडर आपका सामान लेने जा रहा है।',
  ),
  (
    RegExp(r'^(.+) is visible to customers again\.$'),
    (m) => '${m[1]} ग्राहकों को फिर दिखेगा।',
  ),
  (
    RegExp(r'^Order #(\d+): Customer (accepted|declined)'),
    (m) =>
        'ऑर्डर #${m[1]}: ग्राहक ने बदला सामान ${m[2] == 'accepted' ? 'मान लिया' : 'नहीं लिया'}।',
  ),
  (
    RegExp(r'^Shop offered (.+) instead of (.+)\.$'),
    (m) => 'दुकान ने ${m[2]} की जगह ${m[1]} बताया।',
  ),
  (
    RegExp(r'^Customer accepted (.+) instead of (.+)\.$'),
    (m) => 'ग्राहक ने ${m[2]} की जगह ${m[1]} मान लिया।',
  ),
  (
    RegExp(r'^Customer declined the replacement\. (.+) was removed\.$'),
    (m) => 'ग्राहक ने बदला सामान नहीं लिया। ${m[1]} हटा दिया गया।',
  ),
  (
    RegExp(r'^(?:(.+): )?Shop is packing your items\.$'),
    (m) => '${m[1] == null ? '' : '${m[1]}: '}दुकान सामान पैक कर रही है।',
  ),
  (
    RegExp(r'^(?:(.+): )?Your items are packed and ready for pickup\.$'),
    (m) => '${m[1] == null ? '' : '${m[1]}: '}सामान पैक होकर तैयार है।',
  ),
];

String serverTitle(String title, {required bool useHindi}) =>
    useHindi ? _titles[title] ?? title : title;

/// Returns the English text when there is no Hindi for it.
String serverBody(String body, {required bool useHindi}) {
  if (!useHindi) return body;
  final fixed = _bodies[body];
  if (fixed != null) return fixed;
  for (final (pattern, translate) in _patterns) {
    final match = pattern.firstMatch(body);
    if (match != null) return translate(match);
  }
  return body;
}
