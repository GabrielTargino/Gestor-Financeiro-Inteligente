# --- 1. Importações ---
from flask import Flask, request, jsonify
from flask_sqlalchemy import SQLAlchemy
from datetime import datetime
from flask_jwt_extended import create_access_token, get_jwt_identity, jwt_required, JWTManager
from sqlalchemy import func
import random

# Imports para Machine Learning e Estatística (Pandas e SciPy)
import pandas as pd
from scipy import stats


# --- 2. Configuração da Aplicação ---
app = Flask(__name__)

# Configuração do Banco
# ATENÇÃO: Mantenha 'localhost' aqui, pois o Flask está se conectando ao DB local
app.config['SQLALCHEMY_DATABASE_URI'] = 'postgresql://postgres:Targino20@localhost/Finanças'
app.config['SQLALCHEMY_TRACK_MODIFICATIONS'] = False
app.config["JWT_SECRET_KEY"] = "super-secret-key-mude-depois"
jwt = JWTManager(app)

db = SQLAlchemy(app)

# --- 3. Modelos do Banco ---


class Usuario(db.Model):
    id = db.Column(db.Integer, primary_key=True)
    email = db.Column(db.String(120), unique=True, nullable=False)
    senha = db.Column(db.String(120), nullable=False)
    transacoes = db.relationship('Transacao', backref='usuario', lazy=True)


class Transacao(db.Model):
    id = db.Column(db.Integer, primary_key=True)
    descricao = db.Column(db.String(200), nullable=False)
    valor = db.Column(db.Float, nullable=False)
    tipo = db.Column(db.String(20), nullable=False)  # 'entrada' ou 'saida'
    categoria = db.Column(db.String(50), nullable=False)
    data_hora = db.Column(db.DateTime, nullable=False, default=datetime.now)
    usuario_id = db.Column(db.Integer, db.ForeignKey(
        'usuario.id'), nullable=False)

# --- 4. Rotas de Autenticação ---


@app.route('/registrar', methods=['POST'])
def registrar_usuario():
    dados = request.get_json()
    if Usuario.query.filter_by(email=dados['email']).first():
        return jsonify({'erro': 'E-mail já cadastrado'}), 400
    # Cria usuário novo
    novo_usuario = Usuario(email=dados['email'], senha=dados['senha'])
    db.session.add(novo_usuario)
    db.session.commit()
    return jsonify({'mensagem': 'Conta criada!', 'id': novo_usuario.id}), 201


@app.route('/login', methods=['POST'])
def login_usuario():
    dados = request.get_json()
    usuario = Usuario.query.filter_by(email=dados['email']).first()
    if not usuario or usuario.senha != dados['senha']:
        return jsonify({'erro': 'Dados incorretos'}), 401
    # Cria token de acesso
    access_token = create_access_token(identity=str(usuario.id))
    return jsonify(access_token=access_token), 200

# --- 5. Rotas de Gastos (O USO REAL) ---

# ADICIONAR GASTO MANUAL


@app.route('/transacao', methods=['POST'])
@jwt_required()
def adicionar_transacao():
    uid = get_jwt_identity()
    d = request.get_json()

    try:
        data_final = datetime.now()
        if 'data_hora' in d and d['data_hora']:
            data_final = datetime.fromisoformat(d['data_hora'])

        nova = Transacao(
            descricao=d['descricao'],
            valor=float(d['valor']),
            tipo=d.get('tipo', 'saida'),
            categoria=d['categoria'],
            data_hora=data_final,
            usuario_id=int(uid)
        )
        db.session.add(nova)
        db.session.commit()
        return jsonify({'mensagem': 'Salvo com sucesso!'}), 201
    except Exception as e:
        db.session.rollback()
        return jsonify({'erro': f'Erro ao salvar: {str(e)}'}), 500

# ZERAR TUDO (A VASSOURA)


@app.route('/zerar', methods=['DELETE'])
@jwt_required()
def zerar():
    uid = get_jwt_identity()
    try:
        Transacao.query.filter_by(usuario_id=int(uid)).delete()
        db.session.commit()
        return jsonify({'ok': True}), 200
    except Exception as e:
        db.session.rollback()
        return jsonify({'erro': 'Erro ao limpar.'}), 500

# DADOS PARA O GRÁFICO E DASHBOARD


@app.route('/dashboard/resumo', methods=['GET'])
@jwt_required()
def resumo_dashboard():
    uid = int(get_jwt_identity())

    entradas = db.session.query(func.sum(Transacao.valor)).filter_by(
        usuario_id=uid, tipo='entrada').scalar() or 0.0
    saidas = db.session.query(func.sum(Transacao.valor)).filter_by(
        usuario_id=uid, tipo='saida').scalar() or 0.0

    # Lista de recentes
    recentes_query = Transacao.query.filter_by(usuario_id=uid).order_by(
        Transacao.data_hora.desc()).limit(5).all()
    recentes = []
    for t in recentes_query:
        recentes.append({
            'descricao': t.descricao,
            'valor': t.valor,
            'tipo': t.tipo,
            'categoria': t.categoria,
            'data': t.data_hora.strftime('%d/%m %H:%M')
        })

    # Categorias (para o gráfico - só saídas)
    cat_query = db.session.query(Transacao.categoria, func.sum(Transacao.valor))\
        .filter_by(usuario_id=uid, tipo='saida')\
        .group_by(Transacao.categoria).all()
    categorias = {c: v for c, v in cat_query}

    return jsonify({
        'total_entradas': entradas,
        'total_saidas': saidas,
        'saldo': entradas - saidas,
        'categorias': categorias,
        'recentes': recentes
    }), 200

# --- 6. IA INTELIGENTE (ML com Pandas, Análise de Tendência e PREVISÃO) ---


@app.route('/analise-ia', methods=['GET'])
@jwt_required()
def analise_inteligente():
    uid = int(get_jwt_identity())

    # 1. Busca dados e prepara o DataFrame
    transacoes = Transacao.query.filter_by(
        usuario_id=uid).order_by(Transacao.data_hora.asc()).all()

    if not transacoes:
        return jsonify({'titulo': 'Olá!', 'conselho_ia': 'Adicione receitas e despesas para eu analisar.'}), 200

    dados_transacao = [
        {
            # Valores negativos para saídas
            'valor': t.valor if t.tipo == 'entrada' else -t.valor,
            'tipo': t.tipo,
            'categoria': t.categoria,
            'data_hora': t.data_hora
        } for t in transacoes
    ]

    df = pd.DataFrame(dados_transacao)
    df['data_hora'] = pd.to_datetime(df['data_hora'])
    df = df.set_index('data_hora')

    # Calcula o Saldo Atual
    saldo_atual = df['valor'].sum()

    # --- Lógica de Previsão (Forecasting) ---
    saldos_mensais = df['valor'].resample('ME').sum()
    media_mensal_historica = saldos_mensais.mean()
    saldo_projetado = saldo_atual + media_mensal_historica

    # 3. Detecção de Anomalias (Z-Score) - LÓGICA CORRIGIDA

    despesas = df.loc[df['tipo'] == 'saida', 'valor'].abs()

    if len(despesas) >= 5:  # Precisa de dados suficientes para calcular estatísticas

        # 3.1. Calcula o Z-Score APENAS para as despesas
        z_scores_saidas = stats.zscore(despesas, nan_policy='omit')

        # 3.2. Cria uma série vazia com o mesmo INDEX do DataFrame principal (df)
        z_score_completo = pd.Series(pd.NA, index=df.index, dtype='object')

        # 3.3. Atribui os valores do Z-Score APENAS para as linhas que são despesas
        z_score_completo.loc[despesas.index] = z_scores_saidas

        # 3.4. Atribui a série completa (com NaN/NA nas Entradas) à coluna do DF
        df['z_score'] = z_score_completo

        # Define um limite de anomalia (ex: mais de 2 desvios-padrão)
        anomalias = df.loc[(df['z_score'].abs() > 2) & (df['tipo'] == 'saida')]

        if not anomalias.empty:
            gasto_anomalo = anomalias.sort_values(
                by='z_score', ascending=False).iloc[0]
            conselho = (
                # Correção .abs() -> abs()
                f"🚨 Gasto Anômalo! Sua despesa de R$ {abs(gasto_anomalo['valor']):.2f} "
                f"em '{gasto_anomalo['categoria']}' é incomum para seu padrão. Analise-o."
            )
            titulo = "🚨 Anomalia Detectada"
            return jsonify({
                "titulo": titulo,
                "conselho_ia": conselho,
                "saldo_projetado_mes_seguinte": round(saldo_projetado, 2)
            }), 200

    # 4. Análise de Tendência e Projeção (Se não houver anomalias)

    if saldo_projetado < 0 and saldo_atual > 0:
        titulo = "⚠️ Risco de Negativo no Próximo Mês"
        conselho = (
            f"Se continuar no ritmo atual (perda média de R$ {abs(media_mensal_historica):.2f}/mês), "
            f"seu saldo deve chegar a R$ {saldo_projetado:.2f} no próximo mês. Reduza gastos!"
        )
    elif saldo_projetado < 0:
        titulo = "🚨 ALERTA: Déficit Crônico"
        conselho = "Você está perdendo dinheiro consistentemente. Seu foco é aumentar a receita ou cortar despesas drasticamente."
    else:
        titulo = "✨ Previsão Positiva!"
        conselho = (
            f"Com seu ritmo atual (ganho médio de R$ {abs(media_mensal_historica):.2f}/mês), "
            f"esperamos que seu saldo chegue a R$ {saldo_projetado:.2f} no próximo mês. Excelente!"
        )

    return jsonify({
        "titulo": titulo,
        "conselho_ia": conselho,
        "saldo_projetado_mes_seguinte": round(saldo_projetado, 2)
    }), 200


# --- 7. SIMULAÇÃO (PLANO C) ---
@app.route('/sincronizar-simulado', methods=['POST'])
@jwt_required()
def sincronizar_simulado():
    uid = int(get_jwt_identity())

    # Limpa antes de simular
    Transacao.query.filter_by(usuario_id=uid).delete()

    locais = {
        'Alimentação': ['iFood', 'Padaria', 'Burger King'],
        'Transporte': ['Uber', 'Posto Shell', '99 Pop'],
        'Mercado': ['Carrefour', 'Dia', 'Assaí'],
        'Lazer': ['Netflix', 'Cinema', 'Spotify']
    }

    contador = 0
    for _ in range(random.randint(5, 8)):
        cat = random.choice(list(locais.keys()))
        desc = random.choice(locais[cat])
        val = round(random.uniform(20.0, 150.0), 2)

        novo = Transacao(descricao=desc, valor=val,
                         categoria=cat, tipo='saida', usuario_id=uid)
        db.session.add(novo)
        contador += 1

    db.session.commit()
    return jsonify({'mensagem': f'Sincronização concluída! {contador} transações.'}), 201

# --- Comandos finais ---


@app.cli.command("create-db")
def create_db():
    with app.app_context():
        db.create_all()
    print("Banco de dados criado/atualizado!")


if __name__ == '__main__':
    # '0.0.0.0' permite conexão de qualquer lugar na rede
    app.run(host='0.0.0.0', debug=True)
