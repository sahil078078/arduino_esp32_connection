import 'string_constant.dart';

abstract final class DeveloperProfile {
  static const name = 'Sahil Prajapati';
  static const initials = 'SP';
  static const role = 'Flutter and IoT Developer';
  static const github = 'https://github.com/sahil078078';
  static const stackOverflow =
      'https://stackoverflow.com/users/19873077/sahil-prajapati';
  static const quora = 'https://www.quora.com/profile/Sahil-Prajapati-19';

  static String get email => StringConstant.appContactMail;
}
