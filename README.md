# Tempo Ideal de Semáforo

Simulador inteligente de tempos semafóricos baseado na **Fórmula de Webster (1958)** com otimização via **CLP(FD)** em SWI-Prolog.

Projeto desenvolvido para a disciplina de **Lógica** — UFPB / 2025.

## Como funciona

Você descreve um cruzamento (quantas ruas, quantas faixas, volume de carros, presença de pedestres) e o motor calcula quanto tempo cada semáforo deve ficar verde, amarelo e vermelho para minimizar o atraso dos veículos.

O cálculo passa por 8 etapas: fluxo de saturação → razão de fluxo → via crítica por fase → tempo perdido → ciclo ótimo (Webster) → distribuição proporcional → ajuste inteiro (CLP/FD) → estimativa de atraso.

## Pré-requisitos

- **SWI-Prolog** — [swi-prolog.org/download](https://www.swi-prolog.org/Download.html)
- **Python 3.8+** — [python.org/downloads](https://www.python.org/downloads/)
- **Flask** — instalado via pip (passo abaixo)

Após instalar o SWI-Prolog, verifique se o comando `swipl` está acessível no terminal:

```bash
swipl --version
```

Se não for reconhecido, adicione o diretório de instalação do SWI-Prolog ao PATH do sistema.

## Instalação

1. Clone o repositório:

```bash
git clone https://github.com/filipejqueiroga/Tempo-Ideal-Semaforo.git
cd Tempo-Ideal-Semaforo
```

2. Instale a dependência Python:

```bash
pip install flask
```

## Como rodar

Inicie o servidor:

```bash
python api.py
```

Abra no navegador:

```
http://localhost:5000
```

## Uso

1. Selecione o **período do dia** (cada período tem uma intensidade de tráfego associada).

| Período | Horário | Intensidade | Fator |
|---|---|---|---|
| Madrugada | 00:00 – 06:00 | Muito leve | ×0.3 |
| Pico da manhã | 06:00 – 09:00 | Intenso | ×1.3 |
| Entre picos | 09:00 – 16:00 | Moderado | ×1.0 |
| Pico da tarde | 16:00 – 19:00 | Intenso | ×1.3 |
| Noite | 19:00 – 00:00 | Leve | ×0.6 |

2. Configure as **vias do cruzamento**. Cada via tem:

| Campo | Descrição |
|---|---|
| Nome | Identificador da via (ex: "Norte", "Av. Central") |
| Grupo | Vias no mesmo grupo abrem verde ao mesmo tempo (A, B, C...) |
| Faixas | Número de faixas (1 a 6) |
| Fluxo | Volume de carros: baixo (300 vph), médio (600 vph) ou alto (1000 vph) |
| Pedestre | Se a via possui faixa de pedestre |

3. Clique em **Calcular tempos** e veja o resultado com os semáforos animados.

Também é possível carregar cenários de teste prontos pelos botões "Cenário 1" e "Cenário 2".

## Estrutura do projeto

```
├── motor.pl      Motor de cálculo em SWI-Prolog (Webster + CLP/FD)
├── api.py        API Flask que conecta o frontend ao motor Prolog
├── index.html    Interface web do simulador
├── LICENSE        Licença do projeto
└── README.md     Este arquivo
```

### motor.pl

Contém toda a lógica de cálculo em Prolog puro:

- Fórmula de Webster para o ciclo ótimo
- CLP(FD) para distribuição inteira dos tempos de verde
- Estimativa de atraso e nível de serviço (A–F)
- Restrições de pedestre (verde mínimo para travessia segura)
- Saída em JSON para integração com a API

### api.py

Servidor Flask com 3 endpoints:

- `GET /` — serve a interface HTML
- `POST /calcular` — recebe as vias e o período, chama o `swipl` via subprocess, retorna JSON
- `GET /periodos` — retorna os períodos disponíveis

A API converte os níveis qualitativos de fluxo (baixo/médio/alto) para veículos por hora e aplica o fator de intensidade do período antes de enviar ao motor.

### index.html

Interface web com:

- Seletor visual de período do dia com horários e intensidade
- Tabela dinâmica para cadastro de vias
- Cenários de teste pré-configurados
- Exibição dos resultados com semáforos animados em tempo real

## Referência

Webster, F.V. (1958). *Traffic Signal Settings*. Road Research Technical Paper No. 39. Her Majesty's Stationery Office, London.

## Equipe

- Filipe Queiroga
- Josimar
- José Rômulo

Disciplina de Lógica — UFPB / 2025