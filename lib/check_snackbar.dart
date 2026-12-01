import 'package:flutter/material.dart';

void main() {
  print('Checking SnackBarBehavior...');
  print('Available values: ${SnackBarBehavior.values}');

  for (final behavior in SnackBarBehavior.values) {
    final snackBar = SnackBar(
      content: Text('Testing $behavior'),
      behavior: behavior,
    );
    print('Created SnackBar with behavior: ${snackBar.behavior}');
  }
}