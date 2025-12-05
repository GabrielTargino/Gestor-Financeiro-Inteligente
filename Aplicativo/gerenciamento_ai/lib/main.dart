import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:gerenciamento_ai/pagina_principal.dart';

// --- PONTO DE ENTRADA (MAIN) ---
void main() {
  runApp(const GestorAIApp());
}

class GestorAIApp extends StatelessWidget {
  const GestorAIApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Gestor AI', // Título do App
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        // --- TEMA MODERNO ---
        scaffoldBackgroundColor: const Color(0xFFF8FAFC), // Fundo cinza gelo
        primaryColor: const Color(0xFF4F46E5), // Indigo 600

        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF4F46E5),
          primary: const Color(0xFF4F46E5),
          secondary: const Color(0xFF10B981), // Verde
          error: const Color(0xFFF43F5E), // Vermelho
        ),

        useMaterial3: true,
        fontFamily: 'Roboto',

        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          elevation: 0,
          iconTheme: IconThemeData(color: Color(0xFF1E293B)),
          titleTextStyle: TextStyle(
            color: Color(0xFF1E293B),
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      home: const PaginaAuth(),
    );
  }
}

// --- TELA DE LOGIN E CADASTRO ---
class PaginaAuth extends StatefulWidget {
  const PaginaAuth({super.key});
  @override
  State<PaginaAuth> createState() => _PaginaAuthState();
}

class _PaginaAuthState extends State<PaginaAuth> {
  final _emailController = TextEditingController();
  final _senhaController = TextEditingController();

  bool _isLogin = true;
  String _mensagem = '';
  bool _isLoading = false;

  final _storage = const FlutterSecureStorage();

  // --- SEU NOVO IP ---
  final String _meuIP = "192.168.18.49"; // NOVO IP AQUI

  Future<void> _submit() async {
    setState(() {
      _mensagem = '';
      _isLoading = true;
    });

    final endpoint = _isLogin ? 'login' : 'registrar';

    try {
      final response = await http
          .post(
            Uri.parse('http://$_meuIP:5000/$endpoint'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'email': _emailController.text,
              'senha': _senhaController.text,
            }),
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200 || response.statusCode == 201) {
        if (_isLogin) {
          final data = jsonDecode(response.body);
          await _storage.write(key: 'jwt_token', value: data['access_token']);
          if (mounted) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (_) => const PaginaPrincipal()),
            );
          }
        } else {
          setState(() {
            _mensagem = 'Conta criada! Faça login.';
            _isLogin = true;
            _emailController.clear();
            _senhaController.clear();
          });
        }
      } else {
        final erroData = jsonDecode(response.body);
        setState(() {
          _mensagem = 'Erro: ${erroData['erro']}';
        });
      }
    } catch (e) {
      setState(() {
        _mensagem = 'Erro de conexão. Verifique o IP.';
      });
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(30),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.account_balance_wallet,
                size: 64,
                color: Color(0xFF4F46E5),
              ),
              const SizedBox(height: 20),

              Text(
                _isLogin
                    ? 'Bem-vindo ao Gestor AI'
                    : 'Crie a sua conta Gestor AI',
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1E293B),
                ),
              ),
              const SizedBox(height: 40),

              TextField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(
                  labelText: 'E-mail',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  filled: true,
                  fillColor: Colors.white,
                ),
              ),
              const SizedBox(height: 20),

              TextField(
                controller: _senhaController,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: 'Senha',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  filled: true,
                  fillColor: Colors.white,
                ),
              ),
              const SizedBox(height: 30),

              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF4F46E5),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 5,
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : Text(
                          _isLogin ? 'Entrar' : 'Registar',
                          style: const TextStyle(
                            fontSize: 16,
                            color: Colors.white,
                          ),
                        ),
                ),
              ),

              const SizedBox(height: 20),

              TextButton(
                onPressed: () => setState(() {
                  _isLogin = !_isLogin;
                  _mensagem = '';
                }),
                child: Text(
                  _isLogin
                      ? 'Não tem uma conta? Crie agora'
                      : 'Já tem conta? Faça login',
                  style: const TextStyle(color: Color(0xFF64748B)),
                ),
              ),

              if (_mensagem.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    _mensagem,
                    style: TextStyle(
                      color: _mensagem.contains('criada')
                          ? Colors.green
                          : Colors.redAccent,
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
