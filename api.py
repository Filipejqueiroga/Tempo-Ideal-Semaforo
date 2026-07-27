"""
api.py -- API Flask para o Simulador de Semáforos
Projeto: Tempo Ideal de Semáforo -- UFPB / 2025

Faz a ponte entre o frontend HTML e o motor Prolog.
Converte os dados do formulário, chama o SWI-Prolog
via subprocess e devolve o resultado em JSON.

Para rodar:
    pip install flask
    python api.py

Depois abra http://localhost:5000 no navegador.
Requer SWI-Prolog instalado (comando 'swipl' no PATH).
"""

from flask import Flask, request, jsonify, send_file
import subprocess
import json
import os
import re

app = Flask(__name__)


@app.after_request
def cors(response):
    """Permite requisições do próprio navegador (preflight OPTIONS)."""
    response.headers["Access-Control-Allow-Origin"] = "*"
    response.headers["Access-Control-Allow-Headers"] = "Content-Type"
    response.headers["Access-Control-Allow-Methods"] = "GET, POST, OPTIONS"
    return response


# Caminho do motor.pl (mesma pasta deste arquivo)
PASTA = os.path.dirname(os.path.abspath(__file__))
MOTOR = os.path.join(PASTA, "motor.pl")

# ---------------------------------------------------------------
#  Constantes (espelhadas do motor.pl)
# ---------------------------------------------------------------

NIVEIS_FLUXO = {
    "baixo":  300,
    "medio":  600,
    "alto":  1000,
}

FATORES_INTENSIDADE = {
    "muito_leve": 0.3,
    "leve":       0.6,
    "moderado":   1.0,
    "intenso":    1.3,
}

PERIODOS = [
    {
        "id": "madrugada",
        "nome": "Madrugada",
        "horario": "00:00 – 06:00",
        "intensidade": "muito_leve",
        "fator": 0.3,
    },
    {
        "id": "pico_manha",
        "nome": "Pico da manhã",
        "horario": "06:00 – 09:00",
        "intensidade": "intenso",
        "fator": 1.3,
    },
    {
        "id": "entre_picos",
        "nome": "Entre picos",
        "horario": "09:00 – 16:00",
        "intensidade": "moderado",
        "fator": 1.0,
    },
    {
        "id": "pico_tarde",
        "nome": "Pico da tarde",
        "horario": "16:00 – 19:00",
        "intensidade": "intenso",
        "fator": 1.3,
    },
    {
        "id": "noite",
        "nome": "Noite",
        "horario": "19:00 – 00:00",
        "intensidade": "leve",
        "fator": 0.6,
    },
]

CENARIOS = [
    {
        "id": 1,
        "nome": "Cruzamento simples",
        "descricao": "Av. Josefa Taveira × Av. Hilton Souto Maior",
        "vias": [
            {"nome": "Norte", "grupo": "A", "faixas": 2, "fluxo": "alto",  "pedestre": True},
            {"nome": "Sul",   "grupo": "A", "faixas": 2, "fluxo": "medio", "pedestre": False},
            {"nome": "Leste", "grupo": "B", "faixas": 1, "fluxo": "medio", "pedestre": True},
            {"nome": "Oeste", "grupo": "B", "faixas": 1, "fluxo": "baixo", "pedestre": False},
        ],
    },
    {
        "id": 2,
        "nome": "Cruzamento movimentado",
        "descricao": "Avenida com 3 faixas e alto fluxo",
        "vias": [
            {"nome": "Norte", "grupo": "A", "faixas": 3, "fluxo": "alto",  "pedestre": True},
            {"nome": "Sul",   "grupo": "A", "faixas": 2, "fluxo": "alto",  "pedestre": False},
            {"nome": "Leste", "grupo": "B", "faixas": 2, "fluxo": "medio", "pedestre": True},
            {"nome": "Oeste", "grupo": "B", "faixas": 1, "fluxo": "medio", "pedestre": False},
        ],
    },
]

# Mapeia grupo (A, B, C...) para número de fase (1, 2, 3...)
GRUPO_PARA_FASE = {chr(65 + i): i + 1 for i in range(8)}  # A=1, B=2, ..., H=8


# ---------------------------------------------------------------
#  Comunicação com o SWI-Prolog
# ---------------------------------------------------------------

def nome_para_atomo(nome):
    """Converte nome da via para átomo Prolog válido."""
    atomo = nome.strip().lower()
    atomo = re.sub(r"[^a-z0-9_]", "_", atomo)
    atomo = re.sub(r"_+", "_", atomo).strip("_")
    return atomo or "via"


def construir_query(vias_processadas):
    """Monta a query Prolog com todas as vias e o cálculo."""
    partes = ["limpar"]
    for v in vias_processadas:
        partes.append(
            f"adicionar_via({v['atomo']}, {v['fase']}, "
            f"{v['faixas']}, {v['fluxo']}, {v['ped']})"
        )
    partes.append("calcular_json")
    return ", ".join(partes)


def chamar_prolog(query):
    """Executa uma query no SWI-Prolog e retorna o JSON."""
    try:
        resultado = subprocess.run(
            ["swipl", "-g", query, "-t", "halt", MOTOR],
            capture_output=True,
            text=True,
            timeout=15,
        )
    except FileNotFoundError:
        return {
            "erro": "swipl_nao_encontrado",
            "mensagem": "SWI-Prolog não encontrado. Instale em: https://www.swi-prolog.org",
        }
    except subprocess.TimeoutExpired:
        return {"erro": "timeout", "mensagem": "Cálculo demorou demais (limite: 15s)."}

    if resultado.returncode != 0:
        return {
            "erro": "prolog_falhou",
            "mensagem": resultado.stderr.strip() or "Erro desconhecido no Prolog.",
        }

    saida = resultado.stdout.strip()
    if not saida:
        return {"erro": "sem_saida", "mensagem": "O motor não retornou resultado."}

    try:
        return json.loads(saida)
    except json.JSONDecodeError:
        return {
            "erro": "json_invalido",
            "mensagem": f"Saída inesperada do motor: {saida[:200]}",
        }


# ---------------------------------------------------------------
#  Endpoints
# ---------------------------------------------------------------

@app.route("/")
def index():
    """Serve a página HTML."""
    return send_file(os.path.join(PASTA, "index.html"))


@app.route("/periodos", methods=["GET"])
def get_periodos():
    """Retorna os períodos disponíveis."""
    return jsonify(PERIODOS)


@app.route("/cenarios", methods=["GET"])
def get_cenarios():
    """Retorna os cenários de teste."""
    return jsonify(CENARIOS)


@app.route("/calcular", methods=["POST"])
def calcular():
    """
    Recebe as vias e o período, converte os dados,
    chama o motor Prolog e retorna o resultado.

    Body esperado:
    {
        "periodo": "pico_tarde",
        "vias": [
            {"nome": "Norte", "grupo": "A", "faixas": 2,
             "fluxo": "alto", "pedestre": true},
            ...
        ]
    }
    """
    dados = request.get_json()
    if not dados:
        return jsonify({"erro": "JSON inválido ou vazio."}), 400

    periodo_id = dados.get("periodo", "entre_picos")
    vias = dados.get("vias", [])

    if not vias:
        return jsonify({"erro": "Nenhuma via informada."}), 400

    if len(vias) < 2:
        return jsonify({"erro": "Informe pelo menos 2 vias."}), 400

    # Buscar fator do período
    fator = 1.0
    for p in PERIODOS:
        if p["id"] == periodo_id:
            fator = p["fator"]
            break

    # Processar cada via
    vias_processadas = []
    for v in vias:
        nome = v.get("nome", "via")
        grupo = v.get("grupo", "A").upper()
        faixas = int(v.get("faixas", 1))
        nivel = v.get("fluxo", "medio")
        pedestre = v.get("pedestre", False)

        # Converter nível qualitativo -> vph e aplicar fator do período
        fluxo_base = NIVEIS_FLUXO.get(nivel, 600)
        fluxo_ajustado = round(fluxo_base * fator)

        vias_processadas.append({
            "atomo": nome_para_atomo(nome),
            "fase": GRUPO_PARA_FASE.get(grupo, 1),
            "faixas": max(1, min(6, faixas)),
            "fluxo": fluxo_ajustado,
            "ped": "sim" if pedestre else "nao",
        })

    # Montar e executar query Prolog
    query = construir_query(vias_processadas)
    resultado = chamar_prolog(query)

    # Adicionar metadados ao resultado
    if "erro" not in resultado:
        resultado["periodo"] = periodo_id
        resultado["fator"] = fator

    return jsonify(resultado)


# ---------------------------------------------------------------
#  Main
# ---------------------------------------------------------------

if __name__ == "__main__":
    print()
    print("=" * 50)
    print("  Simulador de Semáforos -- UFPB / 2025")
    print("=" * 50)
    print(f"  Motor Prolog: {MOTOR}")
    print(f"  Abra no navegador: http://localhost:5000")
    print("=" * 50)
    print()
    app.run(debug=True, port=5000)