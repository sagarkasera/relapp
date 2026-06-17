class AuthService {
  bool signIn(String email, String password) => email.isNotEmpty && password.isNotEmpty;
  bool signUp(String name, String email, String password) => name.isNotEmpty && email.isNotEmpty && password.isNotEmpty;
}
