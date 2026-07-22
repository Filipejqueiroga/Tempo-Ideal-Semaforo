% ============================================================
%  motor.pl -- Motor de Calculo de Tempos Semaforicos
%  Baseado na Formula de Webster (1958)
%
%  Projeto: Tempo Ideal de Semaforo
%  Disciplina: Logica -- UFPB / 2025
% ============================================================
%
%  USO RAPIDO (no terminal do SWI-Prolog):
%
%    ?- carregar(1).       % carrega cenario de teste 1
%    ?- calcular.          % calcula e imprime os tempos
%    ?- passo_a_passo.     % mostra o calculo detalhado
%    ?- carregar(2).       % troca para cenario 2
%    ?- calcular.          % recalcula
%
%  COMO FUNCIONA:
%    1. O usuario define as vias do cruzamento (fatos Prolog)
%    2. O motor calcula o fluxo de saturacao de cada via
%    3. Aplica a formula de Webster para o ciclo otimo
%    4. Usa CLP(FD) para distribuir o verde entre as fases
%    5. Estima o atraso medio por veiculo (Webster simplif.)
%
% ============================================================

:- use_module(library(clpfd)).
:- use_module(library(lists)).
:- use_module(library(apply)).

% ============================================================
%  ESTRUTURA DE DADOS
%
%  via(Id, Fase, Faixas, Fluxo, Pedestre, Conversao)
%
%  Id        : nome da via (atomo -- ex: norte, sul, leste)
%  Fase      : inteiro (1, 2, 3...)
%              Vias na mesma fase abrem verde ao mesmo tempo.
%  Faixas    : numero de faixas da via (inteiro >= 1)
%  Fluxo     : veiculos por hora -- vph (inteiro >= 0)
%  Pedestre  : sim | nao (presenca de faixa de pedestre)
%  Conversao : nao | esquerda | direita (seta dedicada)
%
% ============================================================
%
%  SOBRE O CAMPO "FLUXO" (veiculos por hora):
%
%  Eh a contagem de quantos carros passam por hora naquela via.
%  Valores de referencia:
%
%    Rua residencial calma ........  100 a 300 vph
%    Via coletora normal ..........  300 a 600 vph
%    Avenida horario de pico ......  600 a 1200 vph
%    Via expressa saturada ........  1200+ vph
%
%  Se preferir usar niveis qualitativos na interface,
%  use o predicado nivel_fluxo/2 para converter:
%    ?- nivel_fluxo(medio, F).
%    F = 600.
%
% ============================================================

:- dynamic via/6.

% Conversao de nivel qualitativo para veiculos/hora
% (util para a interface -- issue #2)
nivel_fluxo(muito_baixo, 150).
nivel_fluxo(baixo,       300).
nivel_fluxo(medio,       600).
nivel_fluxo(alto,       1000).
nivel_fluxo(muito_alto, 1500).


% ============================================================
%  CENARIOS DE TESTE
% ============================================================

%% carregar(+N)
%  Limpa as vias anteriores e carrega o cenario N.
carregar(N) :-
    integer(N),
    retractall(via(_, _, _, _, _, _)),
    (cenario(N)
    ->  format("~n=== Cenario ~w carregado ========================~n", [N]),
        listar_vias
    ;   format("~nCenario ~w nao existe. Disponiveis: 1, 2.~n", [N]),
        fail
    ).

% ----- Cenario 1 ------------------------------------------------
% Cruzamento de 2 fases (simples)
% Inspirado em: Av. Josefa Taveira (N-S) x Av. Hilton Souto Maior (L-O)
% Mangabeira, Joao Pessoa/PB
cenario(1) :-
    assertz(via(norte, 1, 2,  800, sim, nao)),
    assertz(via(sul,   1, 2,  600, nao, nao)),
    assertz(via(leste, 2, 1,  400, sim, nao)),
    assertz(via(oeste, 2, 1,  300, nao, nao)).

% ----- Cenario 2 ------------------------------------------------
% Cruzamento de 3 fases (com conversao a esquerda dedicada)
% Maior complexidade para demonstrar flexibilidade
cenario(2) :-
    assertz(via(norte,    1, 3, 1000, sim, nao)),
    assertz(via(sul,      1, 2,  750, nao, nao)),
    assertz(via(leste,    2, 2,  600, sim, nao)),
    assertz(via(oeste,    2, 1,  500, nao, direita)),
    assertz(via(conv_sul, 3, 1,  200, nao, esquerda)).

% Listar vias carregadas
listar_vias :-
    format("~n  ~w~35|~w~42|~w~52|~w~62|~w~n",
           ['VIA', 'FASE', 'FAIXAS', 'FLUXO', 'PED.']),
    format("  ~`-t~65|~n"),
    forall(
        via(Id, F, Fx, Q, P, _),
        format("  ~w~35|~w~42|~w~52|~w vph~62|~w~n",
               [Id, F, Fx, Q, P])
    ),
    nl.


% ============================================================
%  PARAMETROS DO SISTEMA
% ============================================================

saturacao_base(1800).   % capacidade maxima: veic/hora/faixa
perda_fase(4).          % tempo perdido por mudanca de fase (s)
verde_min(10).          % verde minimo permitido (s)
verde_max(120).         % verde maximo permitido (s)
ped_min(7).             % travessia minima de pedestre (s)
ciclo_min(30).          % ciclo minimo permitido (s)
ciclo_max(180).         % ciclo maximo permitido (s)


% ============================================================
%  FATORES DE AJUSTE DO FLUXO DE SATURACAO
% ============================================================

% Faixa de pedestre reduz a saturacao em 10%
fator_ped(sim, 0.90).
fator_ped(nao, 1.00).

% Conversao a esquerda reduz 15%, a direita 5%
fator_conv(nao,      1.00).
fator_conv(esquerda, 0.85).
fator_conv(direita,  0.95).


% ============================================================
%  CALCULOS FUNDAMENTAIS
% ============================================================

%% saturacao(+Id, -S)
%  Fluxo de saturacao da via Id.
%  Formula: s = base * faixas * fator_pedestre * fator_conversao
saturacao(Id, S) :-
    via(Id, _, Faixas, _, Ped, Conv),
    saturacao_base(Base),
    fator_ped(Ped, Fp),
    fator_conv(Conv, Fc),
    S is Base * Faixas * Fp * Fc.

%% razao(+Id, -Y)
%  Razao de fluxo da via Id: y = q / s
%  Indica quao proxima a via esta da sua capacidade maxima.
%  y < 0.3 = folga  |  y ~ 0.5 = moderado  |  y > 0.8 = critico
razao(Id, Y) :-
    via(Id, _, _, Q, _, _),
    saturacao(Id, S),
    S > 0,
    Y is Q / S.

%% fases(-Fs)
%  Lista ordenada de fases distintas presentes no cruzamento.
fases(Fs) :-
    findall(F, via(_, F, _, _, _, _), Raw),
    sort(Raw, Fs).

%% num_fases(-N)
%  Numero de fases do cruzamento.
num_fases(N) :-
    fases(Fs), length(Fs, N).

%% critica(+Fase, -IdCrit, -YCrit)
%  Via critica da fase = a via com maior razao de fluxo (y).
%  Eh ela que "dita" o tempo minimo de verde daquela fase.
critica(Fase, IdCrit, YCrit) :-
    findall(Y-Id, (via(Id, Fase, _, _, _, _), razao(Id, Y)), Pares),
    Pares \= [],
    sort(0, @>=, Pares, [YCrit-IdCrit | _]).

%% fase_ped(+Fase)
%  Verdadeiro se a fase contem pelo menos uma via com pedestre.
fase_ped(Fase) :-
    via(_, Fase, _, _, sim, _), !.


% ============================================================
%  FORMULA DE WEBSTER (1958)
%
%  Referencia: Webster, F.V. "Traffic Signal Settings"
%  Road Research Technical Paper No. 39, London, 1958.
%
%  Ciclo otimo:  C0 = (1.5 * L + 5) / (1 - Y)
%  Verde/fase:   gi = (yi / Y) * (C0 - L)
%
%  Onde:
%    L = tempo perdido total = n_fases * perda_por_fase
%    Y = soma das razoes de fluxo criticas
%    yi = qi / si (razao da via critica da fase i)
% ============================================================

%% tempo_perdido(-L)
%  Tempo total perdido por ciclo (amarelo + all-red de cada fase).
tempo_perdido(L) :-
    num_fases(N),
    perda_fase(P),
    L is N * P.

%% soma_y(-YTotal)
%  Soma das razoes de fluxo das vias criticas de todas as fases.
soma_y(YTotal) :-
    fases(Fs),
    findall(Yc, (member(F, Fs), critica(F, _, Yc)), Ycs),
    sumlist(Ycs, YTotal).

%% ciclo_webster(-C0)
%  Ciclo otimo de Webster arredondado e limitado ao intervalo.
ciclo_webster(C0) :-
    tempo_perdido(L),
    soma_y(Y),
    (Y >= 1.0
    ->  format("~n!! CRUZAMENTO SATURADO (Y = ~3f >= 1.0)~n", [Y]),
        format("   Os fluxos excedem a capacidade.~n"),
        format("   Sugestao: reduza os fluxos ou aumente faixas.~n"),
        fail
    ;   C_raw is (1.5 * L + 5) / (1.0 - Y),
        ciclo_min(Cmin),
        ciclo_max(Cmax),
        C0 is max(Cmin, min(Cmax, round(C_raw)))
    ).

%% verde_ideal(+Fase, -GIdeal)
%  Verde ideal de Webster (valor real, antes do arredondamento).
verde_ideal(Fase, GIdeal) :-
    critica(Fase, _, Yc),
    soma_y(YTotal),
    ciclo_webster(C0),
    tempo_perdido(L),
    GIdeal is (Yc / YTotal) * (C0 - L).


% ============================================================
%  DISTRIBUICAO DE VERDE COM CLP(FD)
%
%  A formula de Webster calcula valores reais (ex: 16.7s).
%  Como semaforos trabalham com segundos inteiros, usamos
%  CLP(FD) para encontrar a melhor solucao inteira que:
%
%    1. Soma dos verdes = ciclo - tempo_perdido
%    2. Cada verde >= verde_min
%    3. Se tem pedestre, verde >= ped_min
%    4. Cada verde <= verde_max
%    5. Minimiza o desvio em relacao aos ideais de Webster
%
%  A otimizacao usa labeling com min(Custo), onde Custo eh
%  a soma dos quadrados dos desvios: Sigma (Gi - Ideali)^2
% ============================================================

%% calcular
%  Predicado principal: calcula os tempos e imprime o resultado.
calcular :-
    % Verificar se ha vias cadastradas
    (\+ via(_, _, _, _, _, _)
    ->  format("~nNenhuma via cadastrada.~n"),
        format("   Use: carregar(1). ou carregar(2).~n"),
        fail
    ;   true
    ),

    % 1. Ciclo otimo de Webster
    ciclo_webster(Ciclo),
    tempo_perdido(L),
    GTotal is Ciclo - L,

    % 2. Fases e verdes ideais (arredondados)
    fases(Fs),
    length(Fs, NumFases),
    soma_y(YT),
    maplist(verde_ideal_arred(YT, GTotal), Fs, Ideais),

    % 3. Criar variaveis CLP(FD) -- uma por fase
    length(Gs, NumFases),
    verde_min(Vmin),
    verde_max(Vmax),
    Gs ins Vmin..Vmax,

    % 4. Restricao principal: soma dos verdes = total disponivel
    sum(Gs, #=, GTotal),

    % 5. Restricao de pedestre por fase
    restricao_ped(Fs, Gs),

    % 6. Funcao de custo: minimizar desvio dos ideais de Webster
    %    Custo = Sigma (Gi - Ideali)^2
    maplist(criar_desvio, Gs, Ideais, Desvios),
    sum(Desvios, #=, Custo),

    % 7. Resolver minimizando o custo (solucao mais proxima do ideal)
    labeling([min(Custo)], Gs),

    % 8. Imprimir resultado formatado
    imprimir_resultado(Fs, Gs, Ciclo, L, YT),
    !.

%% verde_ideal_arred(+YT, +GTotal, +Fase, -Ideal)
%  Calcula o verde ideal da fase e arredonda para inteiro.
verde_ideal_arred(YT, GTotal, Fase, Ideal) :-
    critica(Fase, _, Yc),
    Ideal is round((Yc / YT) * GTotal).

%% criar_desvio(+G, +Ideal, -D)
%  Cria a variavel de desvio quadratico: D = (G - Ideal)^2
criar_desvio(G, Ideal, D) :-
    D #= (G - Ideal) * (G - Ideal).

%% restricao_ped(+Fases, +Gs)
%  Se alguma OUTRA fase tem pedestre, o verde desta fase
%  deve ser >= ped_min.
%  Logica: pedestres atravessam a rua quando ELA esta vermelha,
%  ou seja, quando OUTRA fase esta verde. Entao o verde da
%  outra fase precisa durar o suficiente pra travessia.
restricao_ped(Fases, Gs) :-
    maplist(restricao_ped_fase(Fases), Fases, Gs).

restricao_ped_fase(TodasFases, Fase, Verde) :-
    (   outra_fase_com_ped(TodasFases, Fase)
    ->  ped_min(Pm), Verde #>= Pm
    ;   true
    ).

outra_fase_com_ped(Fases, Fase) :-
    member(Outra, Fases),
    Outra \= Fase,
    fase_ped(Outra), !.


% ============================================================
%  ESTIMATIVA DE ATRASO (Webster simplificado)
%
%  Formula: d1 = C*(1-lambda)^2 / [2*(1-x*lambda)]
%
%  Onde:
%    lambda = g/C   (proporcao de verde no ciclo)
%    x = q/(s*lambda) (grau de saturacao)
%
%  Interpretacao do atraso:
%    d < 10s   -> excelente (nivel A)
%    d 10-20s  -> bom (nivel B)
%    d 20-35s  -> aceitavel (nivel C)
%    d 35-55s  -> ruim (nivel D)
%    d > 55s   -> critico (nivel E/F)
% ============================================================

%% atraso(+Fase, +Verde, +Ciclo, -Atraso)
%  Estima o atraso medio (s/veiculo) da fase.
atraso(Fase, Verde, Ciclo, Atraso) :-
    critica(Fase, IdCrit, _),
    via(IdCrit, _, _, Q, _, _),
    saturacao(IdCrit, S),
    Lambda is Verde / Ciclo,
    (Lambda > 0, S > 0
    ->  X is Q / (S * Lambda),
        (X < 1.0
        ->  Atraso is Ciclo * (1 - Lambda)**2 / (2 * (1 - X * Lambda))
        ;   Atraso is 999.0
        )
    ;   Atraso is 999.0
    ).

%% nivel_servico(+Atraso, -Nivel)
%  Classifica o atraso em nivel de servico (A a F).
nivel_servico(D, 'A') :- D =< 10, !.
nivel_servico(D, 'B') :- D =< 20, !.
nivel_servico(D, 'C') :- D =< 35, !.
nivel_servico(D, 'D') :- D =< 55, !.
nivel_servico(D, 'E') :- D =< 80, !.
nivel_servico(_, 'F').


% ============================================================
%  IMPRESSAO DOS RESULTADOS
% ============================================================

imprimir_resultado(Fs, Gs, Ciclo, L, YTotal) :-
    format("~n========================================~n"),
    format("  RESULTADO DO CALCULO SEMAFORICO~n"),
    format("========================================~n"),
    format("  Ciclo total:      ~w s~n", [Ciclo]),
    format("  Tempo perdido:    ~w s~n", [L]),
    GTotal is Ciclo - L,
    format("  Verde efetivo:    ~w s~n", [GTotal]),
    format("  Demanda total Y:  ~3f~n", [YTotal]),
    format("----------------------------------------~n"),
    imprimir_fases(Fs, Gs, Ciclo),
    format("========================================~n"),
    format("  Niveis: A(<=10s) B(<=20) C(<=35)~n"),
    format("          D(<=55)  E(<=80) F(>80)~n"),
    format("========================================~n~n").

imprimir_fases([], [], _).
imprimir_fases([F|Fs], [G|Gs], Ciclo) :-
    perda_fase(Lp),
    Vermelho is Ciclo - G - Lp,

    % Via critica e razao
    critica(F, IdCrit, Yc),

    % Atraso e nivel de servico
    atraso(F, G, Ciclo, D),
    nivel_servico(D, Nivel),

    % Grau de saturacao
    via(IdCrit, _, _, Q, _, _),
    saturacao(IdCrit, S),
    Lambda is G / Ciclo,
    (Lambda > 0 -> X is Q / (S * Lambda) ; X is 0),

    format("~n  >> Fase ~w~n", [F]),
    format("     Verde:      ~w s~n", [G]),
    format("     Amarelo:    ~w s~n", [Lp]),
    format("     Vermelho:   ~w s~n", [Vermelho]),
    format("     Via critica: ~w~n", [IdCrit]),
    format("     Razao y:    ~3f~n", [Yc]),
    format("     Saturacao x: ~3f~n", [X]),
    (D < 999
    ->  format("     Atraso:     ~1f s/veic (Nivel ~w)~n", [D, Nivel])
    ;   format("     Atraso:     SATURADO (Nivel F)~n")
    ),
    imprimir_fases(Fs, Gs, Ciclo).


% ============================================================
%  PASSO A PASSO (para apresentacao / debug)
% ============================================================

%% passo_a_passo
%  Mostra cada etapa do calculo de Webster, ideal para
%  entender a logica e apresentar ao professor.
passo_a_passo :-
    (\+ via(_, _, _, _, _, _)
    ->  format("~nNenhuma via cadastrada. Use carregar(N).~n"), fail
    ;   true
    ),

    format("~n============================================~n"),
    format("  CALCULO PASSO A PASSO~n"),
    format("============================================~n"),

    % Passo 1: Saturacao
    format("~n-- PASSO 1: Fluxo de saturacao ---------------~n"),
    format("   Formula: s = 1800 x faixas x f_ped x f_conv~n~n"),
    forall(
        via(Id, Fase, Faixas, Q, Ped, Conv),
        (   saturacao(Id, S),
            fator_ped(Ped, Fp),
            fator_conv(Conv, Fc),
            format("   ~w (fase ~w):~n", [Id, Fase]),
            format("     s = 1800 x ~w x ~2f x ~2f = ~0f vph~n",
                   [Faixas, Fp, Fc, S]),
            razao(Id, Yi),
            format("     fluxo real = ~w vph~n", [Q]),
            format("     razao y = ~w / ~0f = ~4f~n~n", [Q, S, Yi])
        )
    ),

    % Passo 2: Vias criticas
    format("-- PASSO 2: Via critica por fase ---------------~n"),
    format("   (a via com maior y em cada fase)~n~n"),
    fases(Fs),
    forall(
        member(F, Fs),
        (   critica(F, IdC, Yc),
            format("   Fase ~w --> via critica = ~w (y = ~4f)~n", [F, IdC, Yc])
        )
    ),

    % Passo 3: Webster
    format("~n-- PASSO 3: Formula de Webster -----------------~n"),
    soma_y(YT),
    tempo_perdido(L),
    length(Fs, NF),
    perda_fase(PF),
    format("   Numero de fases (n):  ~w~n", [NF]),
    format("   Perda por fase:       ~w s~n", [PF]),
    format("   Tempo perdido (L):    ~w x ~w = ~w s~n", [NF, PF, L]),
    format("   Soma Y:               ~4f~n", [YT]),
    format("~n"),
    format("   C0 = (1.5 x L + 5) / (1 - Y)~n"),
    C_raw is (1.5 * L + 5) / (1.0 - YT),
    format("   C0 = (1.5 x ~w + 5) / (1 - ~4f)~n", [L, YT]),
    Num is 1.5 * L + 5,
    Den is 1.0 - YT,
    format("   C0 = ~1f / ~4f~n", [Num, Den]),
    format("   C0 = ~1f s~n", [C_raw]),
    ciclo_webster(C0),
    format("   C0 arredondado = ~w s~n", [C0]),

    % Passo 4: Distribuicao
    format("~n-- PASSO 4: Distribuicao de verde ---------------~n"),
    GTotal is C0 - L,
    format("   Verde total = C0 - L = ~w - ~w = ~w s~n", [C0, L, GTotal]),
    format("   Formula: gi = (yi / Y) x verde_total~n~n"),
    forall(
        member(Fi, Fs),
        (   critica(Fi, _, Yci),
            GI is (Yci / YT) * GTotal,
            format("   Fase ~w: g = (~4f / ~4f) x ~w = ~1f s~n",
                   [Fi, Yci, YT, GTotal, GI])
        )
    ),

    format("~n   (Valores ajustados por CLP/FD no passo final)~n"),
    format("~n-- Use 'calcular.' para ver o resultado final ---~n"),
    format("============================================~n~n").


% ============================================================
%  PREDICADOS AUXILIARES
% ============================================================

%% adicionar_via(+Id, +Fase, +Faixas, +Fluxo, +Ped, +Conv)
%  Adiciona uma via manualmente (para uso pela interface).
adicionar_via(Id, Fase, Faixas, Fluxo, Ped, Conv) :-
    integer(Fase), Fase > 0,
    integer(Faixas), Faixas > 0,
    integer(Fluxo), Fluxo >= 0,
    member(Ped, [sim, nao]),
    member(Conv, [nao, esquerda, direita]),
    retractall(via(Id, _, _, _, _, _)),
    assertz(via(Id, Fase, Faixas, Fluxo, Ped, Conv)),
    format("  Via '~w' adicionada (fase ~w, ~w faixas, ~w vph).~n",
           [Id, Fase, Faixas, Fluxo]).

%% limpar
%  Remove todas as vias.
limpar :-
    retractall(via(_, _, _, _, _, _)),
    format("  Todas as vias foram removidas.~n").

%% ajuda
%  Mostra os comandos disponiveis.
ajuda :-
    format("~n=== COMANDOS DISPONIVEIS ======================~n"),
    format("  carregar(N).           Carrega cenario N (1 ou 2)~n"),
    format("  calcular.              Calcula tempos do semaforo~n"),
    format("  passo_a_passo.         Mostra calculo detalhado~n"),
    format("  listar_vias.           Lista vias cadastradas~n"),
    format("  limpar.                Remove todas as vias~n"),
    format("  ajuda.                 Mostra esta ajuda~n"),
    format("~n  adicionar_via(Id, Fase, Faixas, Fluxo, Ped, Conv).~n"),
    format("    Exemplo: adicionar_via(norte, 1, 2, 800, sim, nao).~n"),
    format("===============================================~n~n").


% ============================================================
%  MENSAGEM INICIAL
% ============================================================

:- format("~n===================================================~n"),
   format("  Motor de Calculo de Tempos Semaforicos v1.0~n"),
   format("  Baseado na Formula de Webster (1958)~n"),
   format("===================================================~n"),
   format("  Digite 'ajuda.' para ver os comandos.~n"),
   format("  Inicio rapido: carregar(1). depois calcular.~n"),
   format("===================================================~n~n").
