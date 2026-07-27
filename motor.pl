% motor.pl -- Motor de Tempos Semaforicos (Webster, 1958)
% Projeto: Tempo Ideal de Semaforo -- UFPB / 2025
%
% Motor sem I/O de terminal. Retorna dados por unificacao
% ou imprime JSON para integracao com a API Python.
%
% Uso direto no SWI-Prolog:
%   ?- carregar(1), calcular(R).
%
% Uso pela API (imprime JSON no stdout):
%   swipl -g "limpar, adicionar_via(...), calcular_json" -t halt motor.pl

:- use_module(library(clpfd)).
:- use_module(library(lists)).
:- use_module(library(apply)).

:- dynamic via/5.

% via(Id, Fase, Faixas, Fluxo, Pedestre)
%
%   Id        : atomo (norte, sul, leste...)
%   Fase      : inteiro >= 1 (vias na mesma fase abrem juntas)
%   Faixas    : numero de faixas (>= 1)
%   Fluxo     : veiculos por hora (>= 0)
%   Pedestre  : sim | nao


% ==========================================================
%  PARAMETROS
% ==========================================================

saturacao_base(1800).     % capacidade maxima por faixa (vph)
perda_fase(4).            % tempo perdido por mudanca de fase (s)
verde_min(10).
verde_max(120).
ped_min(7).               % travessia minima de pedestre (s)
ciclo_min(30).
ciclo_max(180).

% Fator de pedestre no fluxo de saturacao
fator_ped(sim, 0.90).
fator_ped(nao, 1.00).

% Conversao de nivel qualitativo -> vph
nivel_fluxo(muito_baixo, 150).
nivel_fluxo(baixo,       300).
nivel_fluxo(medio,       600).
nivel_fluxo(alto,       1000).
nivel_fluxo(muito_alto, 1500).


% ==========================================================
%  PERIODOS E INTENSIDADE DE TRAFEGO
%
%  Cada periodo do dia tem uma intensidade associada.
%  O fator multiplica o fluxo base das vias.
% ==========================================================

periodo(madrugada,   muito_leve).
periodo(pico_manha,  intenso).
periodo(entre_picos, moderado).
periodo(pico_tarde,  intenso).
periodo(noite,       leve).

fator_intensidade(muito_leve, 0.3).
fator_intensidade(leve,       0.6).
fator_intensidade(moderado,   1.0).
fator_intensidade(intenso,    1.3).


% ==========================================================
%  CENARIOS DE TESTE
% ==========================================================

carregar(N) :-
    retractall(via(_, _, _, _, _)),
    cenario(N).

% Cenario 1: cruzamento simples (2 fases)
% Inspirado em: Av. Josefa Taveira x Av. Hilton Souto Maior
cenario(1) :-
    assertz(via(norte, 1, 2,  800, sim)),
    assertz(via(sul,   1, 2,  600, nao)),
    assertz(via(leste, 2, 1,  400, sim)),
    assertz(via(oeste, 2, 1,  300, nao)).

% Cenario 2: cruzamento mais movimentado (2 fases, mais faixas)
cenario(2) :-
    assertz(via(norte, 1, 3, 1000, sim)),
    assertz(via(sul,   1, 2,  750, nao)),
    assertz(via(leste, 2, 2,  600, sim)),
    assertz(via(oeste, 2, 1,  500, nao)).


% ==========================================================
%  CALCULOS FUNDAMENTAIS
% ==========================================================

% Fluxo de saturacao: s = base * faixas * f_ped
saturacao(Id, S) :-
    via(Id, _, Faixas, _, Ped),
    saturacao_base(Base),
    fator_ped(Ped, Fp),
    S is Base * Faixas * Fp.

% Razao de fluxo: y = fluxo_real / saturacao
razao(Id, Y) :-
    via(Id, _, _, Q, _),
    saturacao(Id, S),
    S > 0,
    Y is Q / S.

% Lista ordenada de fases distintas
fases(Fs) :-
    findall(F, via(_, F, _, _, _), Raw),
    sort(Raw, Fs).

num_fases(N) :-
    fases(Fs), length(Fs, N).

% Via critica da fase = a com maior razao y
critica(Fase, IdCrit, YCrit) :-
    findall(Y-Id, (via(Id, Fase, _, _, _), razao(Id, Y)), Pares),
    Pares \= [],
    sort(0, @>=, Pares, [YCrit-IdCrit | _]).

% Verdadeiro se a fase tem alguma via com pedestre
fase_ped(Fase) :-
    via(_, Fase, _, _, sim), !.


% ==========================================================
%  FORMULA DE WEBSTER
%
%  Ciclo otimo:  C0 = (1.5 * L + 5) / (1 - Y)
%  Verde/fase:   gi = (yi / Y) * (C0 - L)
% ==========================================================

tempo_perdido(L) :-
    num_fases(N),
    perda_fase(P),
    L is N * P.

soma_y(YTotal) :-
    fases(Fs),
    findall(Yc, (member(F, Fs), critica(F, _, Yc)), Ycs),
    sumlist(Ycs, YTotal).

% Ciclo otimo arredondado e limitado.
% Falha se Y >= 1.0 (cruzamento saturado).
ciclo_webster(C0) :-
    tempo_perdido(L),
    soma_y(Y),
    Y < 1.0,
    C_raw is (1.5 * L + 5) / (1.0 - Y),
    ciclo_min(Cmin),
    ciclo_max(Cmax),
    C0 is max(Cmin, min(Cmax, round(C_raw))).

% Verdadeiro se o cruzamento esta saturado
saturado :-
    soma_y(Y),
    Y >= 1.0.


% ==========================================================
%  CALCULO PRINCIPAL (com CLP/FD)
%
%  Retorna: resultado(Ciclo, Perdido, YTotal, [fase(...)])
%
%  Cada fase:
%    fase(Num, Verde, Amarelo, Vermelho,
%         ViaCritica, Razao, Saturacao, Atraso, Nivel)
% ==========================================================

calcular(resultado(Ciclo, L, YTotal, FasesResult)) :-
    ciclo_webster(Ciclo),
    tempo_perdido(L),
    soma_y(YTotal),
    GTotal is Ciclo - L,

    fases(Fs),
    length(Fs, NumFases),
    maplist(verde_ideal_arred(YTotal, GTotal), Fs, Ideais),

    length(Gs, NumFases),
    verde_min(Vmin), verde_max(Vmax),
    Gs ins Vmin..Vmax,

    sum(Gs, #=, GTotal),
    restricao_ped(Fs, Gs),

    maplist(criar_desvio, Gs, Ideais, Desvios),
    sum(Desvios, #=, Custo),
    labeling([min(Custo)], Gs),

    maplist(montar_fase(Ciclo), Fs, Gs, FasesResult).


verde_ideal_arred(YT, GTotal, Fase, Ideal) :-
    critica(Fase, _, Yc),
    Ideal is round((Yc / YT) * GTotal).

criar_desvio(G, Ideal, D) :-
    D #= (G - Ideal) * (G - Ideal).


% -- Restricao de pedestre --
% Pedestres atravessam quando SUA rua esta vermelha,
% ou seja, quando OUTRA fase esta verde.
% Se outra fase tem pedestre, o verde DESTA fase >= ped_min.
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


% -- Monta o resultado de uma fase --
montar_fase(Ciclo, F, Verde, fase(F, Verde, Amarelo, Vermelho,
                                   IdCrit, Yc, X, Atraso, Nivel)) :-
    perda_fase(Amarelo),
    Vermelho is Ciclo - Verde - Amarelo,
    critica(F, IdCrit, Yc),
    via(IdCrit, _, _, Q, _),
    saturacao(IdCrit, S),
    Lambda is Verde / Ciclo,
    (Lambda > 0 -> X is Q / (S * Lambda) ; X is 0.0),
    atraso(F, Verde, Ciclo, Atraso),
    nivel_servico(Atraso, Nivel).


% ==========================================================
%  ATRASO (Webster simplificado)
%  d = C*(1-lambda)^2 / [2*(1 - x*lambda)]
% ==========================================================

atraso(Fase, Verde, Ciclo, Atraso) :-
    critica(Fase, IdCrit, _),
    via(IdCrit, _, _, Q, _),
    saturacao(IdCrit, S),
    Lambda is Verde / Ciclo,
    (   Lambda > 0, S > 0
    ->  X is Q / (S * Lambda),
        (X < 1.0
        ->  Atraso is Ciclo * (1 - Lambda)**2 / (2 * (1 - X * Lambda))
        ;   Atraso is 999.0
        )
    ;   Atraso is 999.0
    ).

nivel_servico(D, 'A') :- D =< 10, !.
nivel_servico(D, 'B') :- D =< 20, !.
nivel_servico(D, 'C') :- D =< 35, !.
nivel_servico(D, 'D') :- D =< 55, !.
nivel_servico(D, 'E') :- D =< 80, !.
nivel_servico(_, 'F').


% ==========================================================
%  SAIDA JSON (para integracao com a API Python)
% ==========================================================

calcular_json :-
    (   \+ via(_, _, _, _, _)
    ->  write('{"erro":"sem_vias"}')
    ;   saturado
    ->  soma_y(Y),
        format('{"erro":"saturado","demanda":~4f}', [Y])
    ;   calcular(resultado(Ciclo, L, YTotal, Fases))
    ->  format('{"ciclo":~w,"perdido":~w,"demanda":~4f,"fases":[',
               [Ciclo, L, YTotal]),
        escrever_fases_json(Fases),
        write(']}')
    ;   write('{"erro":"falha_calculo"}')
    ).

escrever_fases_json([]).
escrever_fases_json([F]) :-
    escrever_fase_json(F).
escrever_fases_json([F|Fs]) :-
    Fs \= [],
    escrever_fase_json(F),
    write(','),
    escrever_fases_json(Fs).

escrever_fase_json(fase(Num, Verde, Amarelo, Vermelho,
                        IdCrit, _Yc, _X, Atraso, Nivel)) :-
    format('{"fase":~w,"verde":~w,"amarelo":~w,"vermelho":~w,',
           [Num, Verde, Amarelo, Vermelho]),
    format('"via_critica":"~w",', [IdCrit]),
    (   Atraso < 999
    ->  format('"atraso":~1f,"nivel":"~w"}', [Atraso, Nivel])
    ;   write('"atraso":999.0,"nivel":"F"}')
    ).


% ==========================================================
%  UTILITARIOS
% ==========================================================

adicionar_via(Id, Fase, Faixas, Fluxo, Ped) :-
    integer(Fase), Fase > 0,
    integer(Faixas), Faixas > 0,
    integer(Fluxo), Fluxo >= 0,
    member(Ped, [sim, nao]),
    retractall(via(Id, _, _, _, _)),
    assertz(via(Id, Fase, Faixas, Fluxo, Ped)).

limpar :-
    retractall(via(_, _, _, _, _)).

listar_vias(Vias) :-
    findall(via(Id, F, Fx, Q, P), via(Id, F, Fx, Q, P), Vias).