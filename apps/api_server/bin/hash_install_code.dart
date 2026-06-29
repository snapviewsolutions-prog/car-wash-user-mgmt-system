import 'package:bcrypt/bcrypt.dart';

void main(List<String> args) {
  final code = args.isEmpty ? 'DEMO-INSTALL' : args.first;
  print(BCrypt.hashpw(code, BCrypt.gensalt()));
}
