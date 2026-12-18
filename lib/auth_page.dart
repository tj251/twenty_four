import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class AuthPage extends StatefulWidget {
  final ValueChanged<bool> onBusyChanged;

  const AuthPage({
    super.key,
    required this.onBusyChanged,
  });

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final _formKey = GlobalKey<FormState>();

  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _nameController = TextEditingController();

  bool isLogin = true;
  bool isLoading = false;

  String errorMessage = '';

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (isLoading ||
        !_formKey.currentState!.validate()) {
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      isLoading = true;
      errorMessage = '';
    });

    widget.onBusyChanged(true);

    bool accountCreated = false;

    try {
      final email = _emailController.text.trim();
      final password = _passwordController.text;
      final name = _nameController.text.trim();

      UserCredential credential;

      if (isLogin) {
        // 로그인
        credential = await FirebaseAuth.instance
            .signInWithEmailAndPassword(
          email: email,
          password: password,
        );
      } else {
        // 회원가입
        credential = await FirebaseAuth.instance
            .createUserWithEmailAndPassword(
          email: email,
          password: password,
        );

        accountCreated = true;

        // Authentication에 이름 저장
        await credential.user!.updateDisplayName(name);
      }

      final user = credential.user!;

      // Firestore에 회원 정보 저장
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .set({
        'uid': user.uid,
        'email': email,
        'name': isLogin
            ? (user.displayName ?? '')
            : name,
        if (!isLogin)
          'createdAt': FieldValue.serverTimestamp(),
        'lastLoginAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

    } catch (e) {
      if (FirebaseAuth.instance.currentUser != null) {
        try {
          await FirebaseAuth.instance.signOut();
        } catch (_) {}
      }

      String message = '오류가 발생했습니다. 다시 시도해주세요.';

      if (e is FirebaseException) {
        switch (e.code) {
          case 'email-already-in-use':
            message = '이미 가입된 이메일입니다.';
            break;

          case 'invalid-email':
            message = '올바른 이메일을 입력해주세요.';
            break;

          case 'weak-password':
            message = '비밀번호는 6자 이상이어야 합니다.';
            break;

          case 'wrong-password':
          case 'user-not-found':
          case 'invalid-credential':
            message = '이메일 또는 비밀번호가 올바르지 않습니다.';
            break;

          case 'network-request-failed':
            message = '인터넷 연결을 확인해주세요.';
            break;

          case 'permission-denied':
            message = 'Firestore 보안 규칙을 확인해주세요.';
            break;

          case 'too-many-requests':
            message = '잠시 후 다시 시도해주세요.';
            break;

          default:
            message = '오류: ${e.code}';
        }
      }

      if (accountCreated) {
        message += '\n계정은 생성되었습니다. 오류 해결 후 로그인해주세요.';
      }

      if (mounted) {
        setState(() => errorMessage = message);
      }
    } finally {
      if (mounted) {
        setState(() => isLoading = false);
      }

      widget.onBusyChanged(false);
    }
  }

  void switchMode() {
    setState(() {
      isLogin = !isLogin;
      errorMessage = '';
      _passwordController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;

    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: 420,
            ),
            child: Column(
              children: [
                Text(
                  '스물네:조각',
                  style: TextStyle(
                    fontSize: 38,
                    fontWeight: FontWeight.bold,
                    color: primary,
                    letterSpacing: -1.5,
                  ),
                ),

                const SizedBox(height: 10),

                Text(
                  '계절의 순간을 기록하다',
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.grey.shade600,
                  ),
                ),

                const SizedBox(height: 36),

                Container(
                  padding: const EdgeInsets.all(32),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.04),
                        blurRadius: 20,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment:
                          CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          isLogin ? '로그인' : '회원가입',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 23,
                            fontWeight: FontWeight.bold,
                          ),
                        ),

                        const SizedBox(height: 28),

                        if (!isLogin) ...[
                          TextFormField(
                            controller: _nameController,
                            enabled: !isLoading,
                            decoration: const InputDecoration(
                              labelText: '이름',
                            ),
                            validator: (value) {
                              if (value == null ||
                                  value.trim().isEmpty) {
                                return '이름을 입력해주세요.';
                              }
                              return null;
                            },
                          ),

                          const SizedBox(height: 16),
                        ],

                        TextFormField(
                          controller: _emailController,
                          enabled: !isLoading,
                          keyboardType:
                              TextInputType.emailAddress,
                          decoration: const InputDecoration(
                            labelText: '이메일',
                          ),
                          validator: (value) {
                            if (value == null ||
                                !RegExp(
                                  r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
                                ).hasMatch(value.trim())) {
                              return '올바른 이메일을 입력해주세요.';
                            }
                            return null;
                          },
                        ),

                        const SizedBox(height: 16),

                        TextFormField(
                          controller: _passwordController,
                          enabled: !isLoading,
                          obscureText: true,
                          decoration: const InputDecoration(
                            labelText: '비밀번호',
                          ),
                          validator: (value) {
                            if (value == null ||
                                value.length < 6) {
                              return '비밀번호는 6자 이상이어야 합니다.';
                            }
                            return null;
                          },
                          onFieldSubmitted: (_) => submit(),
                        ),

                        if (errorMessage.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          Text(
                            errorMessage,
                            style: const TextStyle(
                              color: Colors.red,
                              fontSize: 13,
                            ),
                          ),
                        ],

                        const SizedBox(height: 25),

                        SizedBox(
                          height: 48,
                          child: ElevatedButton(
                            onPressed:
                                isLoading ? null : submit,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: primary,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(8),
                              ),
                            ),
                            child: isLoading
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child:
                                        CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(
                                    isLogin
                                        ? '로그인'
                                        : '회원가입',
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                          ),
                        ),

                        const SizedBox(height: 16),

                        Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment:
                              WrapCrossAlignment.center,
                          children: [
                            Text(
                              isLogin
                                  ? '계정이 없으신가요?'
                                  : '이미 계정이 있으신가요?',
                              style: const TextStyle(fontSize: 13),
                            ),
                            TextButton(
                              onPressed:
                                  isLoading ? null : switchMode,
                              child: Text(
                                isLogin ? '회원가입' : '로그인',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}