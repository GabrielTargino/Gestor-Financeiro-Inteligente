import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:image_picker/image_picker.dart'; // NOVO: Para câmera/galeria
import 'dart:io';
import 'dart:async';

class PaginaPrincipal extends StatefulWidget {
  const PaginaPrincipal({super.key});
  @override
  State<PaginaPrincipal> createState() => _PaginaPrincipalState();
}

class _PaginaPrincipalState extends State<PaginaPrincipal> {
  String? _token;
  final _storage = const FlutterSecureStorage();
  final ImagePicker _picker = ImagePicker();
  final String _meuIP = "192.168.18.49"; // NOVO IP AQUI

  // Estado
  int _abaAtual = 0;
  bool _carregando = false;

  // Dados
  double _entradas = 0;
  double _saidas = 0;
  double _saldo = 0;
  Map<String, double> _categorias = {};
  List<dynamic> _recentes = [];

  // IA
  String _tituloIA = 'IA em espera';
  String _conselhoIA = 'Toque na aba de IA para analisar.';

  // Formulário
  final _valorCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  String _tipoSel = 'saida';
  String _catSel = 'Alimentação';

  // Cores do Tema
  final Color _primary = const Color(0xFF4F46E5);
  final Color _bg = const Color(0xFFF8FAFC);
  final Color _textDark = const Color(0xFF1E293B);
  final Color _textLight = const Color(0xFF64748B);
  final Color _green = const Color(0xFF10B981);
  final Color _red = const Color(0xFFF43F5E);

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _valorCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    _token = await _storage.read(key: 'jwt_token');
    if (_token != null) {
      _buscarDados();
    }
  }

  // FUNÇÕES DE OCR - NOVA LÓGICA

  void _capturarFoto() async {
    final XFile? image = await _picker.pickImage(source: ImageSource.camera);
    if (image != null) {
      _enviarOCR(image);
    }
  }

  Future<void> _enviarOCR(XFile image) async {
    setState(() => _carregando = true);

    try {
      // 1. Converte a imagem para Base64
      final bytes = await image.readAsBytes();
      final base64Image = base64Encode(bytes);

      // 2. Envia para a nova rota de OCR no Flask
      final res = await http
          .post(
            Uri.parse('http://$_meuIP:5000/transacao/ocr'),
            headers: {
              'Authorization': 'Bearer $_token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'imagem_base64': base64Image}),
          )
          .timeout(const Duration(seconds: 30));

      setState(() => _carregando = false);

      if (res.statusCode == 201) {
        final d = jsonDecode(res.body);

        // Chamamos a modal para exibir os dados preenchidos!
        _modalAdicionar(
          valorOCR: (d['valor'] as num).toString(),
          descOCR: d['descricao'],
        );

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Dados extraídos! Revise e salve.'),
            backgroundColor: Colors.blue,
          ),
        );
      } else {
        final erroData = jsonDecode(res.body);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erro OCR: ${erroData['erro']}'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } catch (e) {
      setState(() => _carregando = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Erro de conexão ou timeout do OCR.'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }
  // FIM FUNÇÕES DE OCR

  Future<void> _buscarDados() async {
    setState(() => _carregando = true);
    try {
      final res = await http.get(
        Uri.parse('http://$_meuIP:5000/dashboard/resumo'),
        headers: {'Authorization': 'Bearer $_token'},
      );
      if (res.statusCode == 200) {
        final d = jsonDecode(res.body);
        setState(() {
          _entradas = (d['total_entradas'] as num).toDouble();
          _saidas = (d['total_saidas'] as num).toDouble();
          _saldo = (d['saldo'] as num).toDouble();
          _recentes = d['recentes'] ?? [];

          final Map<String, dynamic> cats = d['categorias'];
          _categorias = {};
          cats.forEach((k, v) => _categorias[k] = (v as num).toDouble());
        });
      }
    } catch (e) {
      print(e);
    }
    setState(() => _carregando = false);
  }

  Future<void> _pedirIA() async {
    setState(() => _carregando = true);
    try {
      final res = await http.get(
        Uri.parse('http://$_meuIP:5000/analise-ia'),
        headers: {'Authorization': 'Bearer $_token'},
      );
      if (res.statusCode == 200) {
        final d = jsonDecode(res.body);
        setState(() {
          _tituloIA = d['titulo'];
          _conselhoIA = d['conselho_ia'];
        });
      }
    } catch (e) {}
    setState(() => _carregando = false);
  }

  Future<void> _adicionar() async {
    try {
      final res = await http.post(
        Uri.parse('http://$_meuIP:5000/transacao'),
        headers: {
          'Authorization': 'Bearer $_token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'descricao': _descCtrl.text,
          'valor': _valorCtrl.text,
          'tipo': _tipoSel,
          'categoria': _catSel,
          'data_hora': DateTime.now().toIso8601String(),
        }),
      );
      if (res.statusCode == 201) {
        Navigator.pop(context);
        _descCtrl.clear();
        _valorCtrl.clear();
        _buscarDados();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Salvo!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {}
  }

  // ASSINATURA DA FUNÇÃO MUDADA PARA RECEBER DADOS DO OCR
  void _modalAdicionar({String? valorOCR, String? descOCR}) {
    // 1. Preenche os campos se houver dados do OCR
    if (valorOCR != null) _valorCtrl.text = valorOCR;
    if (descOCR != null) _descCtrl.text = descOCR;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: EdgeInsets.fromLTRB(
            24,
            24,
            24,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "Nova Transação",
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: _textDark,
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: _buildChip(
                      'Despesa',
                      'saida',
                      Colors.red.shade50,
                      _red,
                      setModal,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildChip(
                      'Receita',
                      'entrada',
                      Colors.green.shade50,
                      _green,
                      setModal,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              TextField(
                controller: _valorCtrl,
                keyboardType: TextInputType.number,
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  color: _tipoSel == 'saida' ? _red : _green,
                ),
                decoration: const InputDecoration(
                  prefixText: 'R\$ ',
                  border: InputBorder.none,
                  hintText: '0.00',
                ),
              ),
              const Divider(),
              TextField(
                controller: _descCtrl,
                decoration: const InputDecoration(
                  labelText: "Descrição",
                  border: InputBorder.none,
                  icon: Icon(LucideIcons.pencil),
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField(
                value: _catSel,
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  icon: Icon(LucideIcons.tag),
                ),
                items:
                    (_tipoSel == 'saida'
                            ? [
                                'Alimentação',
                                'Transporte',
                                'Mercado',
                                'Lazer',
                                'Assinatura',
                              ]
                            : ['Salário', 'Freelance', 'Investimento'])
                        .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                        .toList(),
                onChanged: (v) => setModal(() => _catSel = v.toString()),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _adicionar,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primary,
                    padding: const EdgeInsets.all(16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    "Salvar",
                    style: TextStyle(color: Colors.white, fontSize: 16),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildChip(
    String label,
    String valor,
    Color bg,
    Color text,
    StateSetter setModal,
  ) {
    return GestureDetector(
      onTap: () => setModal(() => _tipoSel = valor),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: _tipoSel == valor ? bg : Colors.grey.shade100,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: _tipoSel == valor ? text : Colors.transparent,
          ),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: _tipoSel == valor ? text : Colors.grey,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: _primary,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                LucideIcons.brainCircuit,
                color: Colors.white,
                size: 18,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              "Gestor AI",
              style: TextStyle(color: _textDark, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        actions: [
          // NOVO: Botão de Scan/OCR
          IconButton(
            onPressed: _capturarFoto,
            icon: Icon(LucideIcons.scan, color: _primary),
          ),
          // Seu botão de refresh
          IconButton(
            onPressed: _init,
            icon: const Icon(LucideIcons.refreshCcw, color: Colors.grey),
          ),
        ],
      ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : (_abaAtual == 0 ? _buildDashboard() : _buildIA()),
      // FAB agora chama a modal sem argumentos (para entrada manual)
      floatingActionButton: FloatingActionButton(
        onPressed: () => _modalAdicionar(),
        backgroundColor: _primary,
        child: const Icon(LucideIcons.plus, color: Colors.white),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      bottomNavigationBar: BottomAppBar(
        color: Colors.white,
        shape: const CircularNotchedRectangle(),
        notchMargin: 8,
        child: SizedBox(
          height: 60,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              IconButton(
                onPressed: () => setState(() => _abaAtual = 0),
                icon: Icon(
                  LucideIcons.home,
                  color: _abaAtual == 0 ? _primary : Colors.grey,
                ),
              ),
              const SizedBox(width: 40),
              IconButton(
                onPressed: () {
                  setState(() => _abaAtual = 1);
                  _pedirIA();
                },
                icon: Icon(
                  LucideIcons.zap,
                  color: _abaAtual == 1 ? _primary : Colors.grey,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ... (Funções _buildDashboard e _buildIA continuam aqui)

  Widget _buildDashboard() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Card Saldo
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [_primary, const Color(0xFF7C3AED)],
              ),
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: _primary.withOpacity(0.3),
                  blurRadius: 20,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Saldo Total',
                  style: TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 5),
                Text(
                  'R\$ ${_saldo.toStringAsFixed(2)}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          LucideIcons.arrowDownCircle,
                          color: Colors.white70,
                          size: 16,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'Saídas R\$ ${_saidas.toStringAsFixed(2)}',
                          style: const TextStyle(color: Colors.white),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        const Icon(
                          LucideIcons.arrowUpCircle,
                          color: Colors.white70,
                          size: 16,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'Entradas R\$ ${_entradas.toStringAsFixed(2)}',
                          style: const TextStyle(color: Colors.white),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 25),
          Text(
            "Recentes",
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: _textDark,
            ),
          ),
          const SizedBox(height: 15),

          if (_recentes.isEmpty)
            const Center(
              child: Text(
                "Sem transações.",
                style: TextStyle(color: Colors.grey),
              ),
            ),

          ..._recentes.map(
            (t) => Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey.shade100),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: (t['tipo'] == 'entrada' ? _green : _red)
                          .withOpacity(0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      t['tipo'] == 'entrada'
                          ? LucideIcons.trendingUp
                          : LucideIcons.shoppingBag,
                      color: t['tipo'] == 'entrada' ? _green : _red,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 15),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t['descricao'],
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: _textDark,
                          ),
                        ),
                        Text(
                          t['categoria'],
                          style: TextStyle(color: _textLight, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    (t['tipo'] == 'entrada' ? '+ ' : '- ') +
                        "R\$ ${t['valor']}",
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: t['tipo'] == 'entrada' ? _green : _textDark,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIA() {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(color: Colors.grey.withOpacity(0.1), blurRadius: 20),
              ],
            ),
            child: Icon(LucideIcons.sparkles, size: 50, color: _primary),
          ),
          const SizedBox(height: 30),
          Text(
            _tituloIA,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: _textDark,
            ),
          ),
          const SizedBox(height: 15),
          Text(
            _conselhoIA,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16, color: _textLight, height: 1.5),
          ),
        ],
      ),
    );
  }
}
