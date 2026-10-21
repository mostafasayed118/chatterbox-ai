import 'package:flutter/material.dart';

void navigatePush({required BuildContext context, required Widget screen}) {
  Navigator.push<void>(
    context,
    MaterialPageRoute<void>(builder: (context) => screen),
  );
}
