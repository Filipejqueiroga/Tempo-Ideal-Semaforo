:- encoding(utf8).
:- use_module(library(readutil)).
:- use_module(library(lists)).

/*
   INTERFACE DO SIMULADOR DE SEMÁFOROS

   Para iniciar, carregue este arquivo no SWI-Prolog e execute:

       ?- iniciar.

   Integração com o motor da equipe:
   - Se existir um predicado calcular_plano/3, a interface o chamará assim:

       calcular_plano(Vias, Horario, Resultados).

   - Enquanto esse predicado não estiver carregado, será usado um cálculo
     provisório apenas para testar a interface.
*/

% -----------------------------------------------------------------------------
% INÍCIO E MENU PRINCIPAL
% -----------------------------------------------------------------------------

iniciar :-
    nl,
    cabecalho,
    menu_principal.

cabecalho :-
    writeln('================================================='),
    writeln('       SIMULADOR DE TEMPOS DE SEMÁFOROS'),
    writeln('=================================================').

menu_principal :-
    repeat,
    exibir_menu,
    ler_inteiro_faixa('Escolha uma opção: ', 1, 4, Opcao),
    executar_opcao(Opcao),
    ( Opcao =:= 4 -> ! ; fail ).

exibir_menu :-
    nl,
    writeln('1 - Executar cenário de teste 1'),
    writeln('2 - Executar cenário de teste 2'),
    writeln('3 - Cadastrar um cruzamento'),
    writeln('4 - Sair'),
    nl.

executar_opcao(1) :-
    cenario_teste(1, Horario, Vias),
    executar_simulacao(Horario, Vias),
    pausar.

executar_opcao(2) :-
    cenario_teste(2, Horario, Vias),
    executar_simulacao(Horario, Vias),
    pausar.

executar_opcao(3) :-
    cadastrar_cruzamento(Horario, Vias),
    executar_simulacao(Horario, Vias),
    pausar.

executar_opcao(4) :-
    nl,
    writeln('Programa encerrado.').

% -----------------------------------------------------------------------------
% CADASTRO DO CRUZAMENTO
% -----------------------------------------------------------------------------

cadastrar_cruzamento(Horario, Vias) :-
    nl,
    writeln('========== CADASTRO DO CRUZAMENTO =========='),
    escolher_horario(Horario),
    ler_inteiro_faixa('Quantidade de vias (2 a 8): ', 2, 8, Quantidade),
    cadastrar_vias(1, Quantidade, [], Vias).

cadastrar_vias(Indice, Quantidade, Acumulador, Vias) :-
    Indice > Quantidade,
    reverse(Acumulador, Vias).

cadastrar_vias(Indice, Quantidade, Acumulador, Vias) :-
    Indice =< Quantidade,
    nl,
    format('---------- VIA ~d ----------~n', [Indice]),
    ler_texto_obrigatorio('Nome da via: ', Nome),
    ler_inteiro_faixa('Número de faixas (1 a 6): ', 1, 6, Faixas),
    escolher_fluxo(Fluxo),
    escolher_sim_nao('Possui faixa de pedestres?', Pedestres),
    escolher_conversao(Conversao),
    NovaVia = via(Nome, Faixas, Fluxo, Pedestres, Conversao),
    ProximoIndice is Indice + 1,
    cadastrar_vias(ProximoIndice, Quantidade,
                   [NovaVia | Acumulador], Vias).

escolher_horario(Horario) :-
    nl,
    writeln('Período do dia:'),
    writeln('1 - Pico da manhã'),
    writeln('2 - Entre picos'),
    writeln('3 - Pico da tarde'),
    writeln('4 - Noite'),
    ler_inteiro_faixa('Escolha: ', 1, 4, Opcao),
    horario_por_opcao(Opcao, Horario).

horario_por_opcao(1, pico_manha).
horario_por_opcao(2, entre_picos).
horario_por_opcao(3, pico_tarde).
horario_por_opcao(4, noite).

escolher_fluxo(Fluxo) :-
    nl,
    writeln('Nível de fluxo:'),
    writeln('1 - Baixo'),
    writeln('2 - Médio'),
    writeln('3 - Alto'),
    ler_inteiro_faixa('Escolha: ', 1, 3, Opcao),
    fluxo_por_opcao(Opcao, Fluxo).

fluxo_por_opcao(1, baixo).
fluxo_por_opcao(2, medio).
fluxo_por_opcao(3, alto).

escolher_sim_nao(Pergunta, Resposta) :-
    nl,
    format('~a~n', [Pergunta]),
    writeln('1 - Sim'),
    writeln('2 - Não'),
    ler_inteiro_faixa('Escolha: ', 1, 2, Opcao),
    sim_nao_por_opcao(Opcao, Resposta).

sim_nao_por_opcao(1, sim).
sim_nao_por_opcao(2, nao).

escolher_conversao(Conversao) :-
    nl,
    writeln('Sinal de seta dedicado:'),
    writeln('1 - Nenhum'),
    writeln('2 - Conversão à esquerda'),
    writeln('3 - Conversão à direita'),
    ler_inteiro_faixa('Escolha: ', 1, 3, Opcao),
    conversao_por_opcao(Opcao, Conversao).

conversao_por_opcao(1, nenhuma).
conversao_por_opcao(2, esquerda).
conversao_por_opcao(3, direita).

% -----------------------------------------------------------------------------
% CHAMADA DO MOTOR PROLOG
% -----------------------------------------------------------------------------

executar_simulacao(Horario, Vias) :-
    nl,
    writeln('Calculando o plano semafórico...'),
    ( executar_motor(Horario, Vias, Resultados) ->
        exibir_resultados(Horario, Resultados)
    ;
        nl,
        writeln('Não foi possível calcular o plano semafórico.')
    ).

executar_motor(Horario, Vias, Resultados) :-
    ( current_predicate(calcular_plano/3) ->
        calcular_plano(Vias, Horario, Resultados)
    ;
        calcular_plano_demo(Horario, Vias, Resultados)
    ).

% -----------------------------------------------------------------------------
% MOTOR PROVISÓRIO PARA TESTAR A INTERFACE
% Substituir pelo motor definitivo desenvolvido pela equipe.
% -----------------------------------------------------------------------------

calcular_plano_demo(_Horario, Vias, Resultados) :-
    maplist(peso_via, Vias, Pesos),
    sum_list(Pesos, PesoTotal),
    maplist(calcular_resultado(PesoTotal), Vias, Resultados).

peso_via(via(_, Faixas, Fluxo, Pedestres, Conversao), Peso) :-
    fator_fluxo(Fluxo, FatorFluxo),
    bonus_pedestre(Pedestres, BonusPedestre),
    bonus_conversao(Conversao, BonusConversao),
    Peso is Faixas * FatorFluxo + BonusPedestre + BonusConversao.

fator_fluxo(baixo, 1).
fator_fluxo(medio, 2).
fator_fluxo(alto, 3).

bonus_pedestre(sim, 1).
bonus_pedestre(nao, 0).

bonus_conversao(nenhuma, 0).
bonus_conversao(esquerda, 1).
bonus_conversao(direita, 1).

calcular_resultado(PesoTotal,
                   via(Nome, _Faixas, Fluxo, _Pedestres, Conversao),
                   resultado(Nome, Fluxo, Conversao,
                             VerdePrincipal, TempoSeta,
                             VerdeTotal, Vermelho)) :-
    peso_via(via(Nome, _Faixas, Fluxo, _Pedestres, Conversao), Peso),
    VerdeProporcional is round((100 * Peso) / PesoTotal),
    limitar(15, 60, VerdeProporcional, VerdeTotal),
    dividir_verde(Conversao, VerdeTotal, VerdePrincipal, TempoSeta),
    Vermelho is 120 - VerdeTotal.

limitar(Minimo, _Maximo, Valor, Minimo) :-
    Valor < Minimo,
    !.
limitar(_Minimo, Maximo, Valor, Maximo) :-
    Valor > Maximo,
    !.
limitar(_Minimo, _Maximo, Valor, Valor).

dividir_verde(nenhuma, VerdeTotal, VerdeTotal, 0).
dividir_verde(Conversao, VerdeTotal, VerdePrincipal, TempoSeta) :-
    Conversao \= nenhuma,
    TempoCalculado is round(VerdeTotal * 0.25),
    TempoSeta is max(5, TempoCalculado),
    VerdePrincipal is VerdeTotal - TempoSeta.

% -----------------------------------------------------------------------------
% EXIBIÇÃO DOS RESULTADOS
% -----------------------------------------------------------------------------

exibir_resultados(Horario, Resultados) :-
    nome_horario(Horario, NomeHorario),
    nl,
    writeln('================================================='),
    writeln('              PLANO SEMAFÓRICO'),
    writeln('================================================='),
    format('Período: ~a~n', [NomeHorario]),
    writeln('Tempo total do ciclo: 120 segundos'),
    forall(member(Resultado, Resultados),
           exibir_resultado(Resultado)),
    writeln('================================================='),
    writeln('Observação: nesta versão, o cálculo é provisório.'),
    writeln('O motor definitivo da equipe substituirá essa parte.').

exibir_resultado(resultado(Nome, Fluxo, Conversao,
                           VerdePrincipal, TempoSeta,
                           VerdeTotal, Vermelho)) :-
    nome_fluxo(Fluxo, NomeFluxo),
    nl,
    format('Via: ~s~n', [Nome]),
    format('Fluxo: ~a~n', [NomeFluxo]),
    format('Verde principal: ~d segundos~n', [VerdePrincipal]),
    exibir_conversao(Conversao, TempoSeta),
    format('Verde total: ~d segundos~n', [VerdeTotal]),
    format('Vermelho: ~d segundos~n', [Vermelho]).

exibir_conversao(nenhuma, _TempoSeta) :-
    writeln('Sinal de seta: não possui').
exibir_conversao(Conversao, TempoSeta) :-
    Conversao \= nenhuma,
    nome_conversao(Conversao, NomeConversao),
    format('Seta para conversão à ~a: ~d segundos~n',
           [NomeConversao, TempoSeta]).

nome_horario(pico_manha, 'Pico da manhã').
nome_horario(entre_picos, 'Entre picos').
nome_horario(pico_tarde, 'Pico da tarde').
nome_horario(noite, 'Noite').

nome_fluxo(baixo, 'Baixo').
nome_fluxo(medio, 'Médio').
nome_fluxo(alto, 'Alto').

nome_conversao(esquerda, 'esquerda').
nome_conversao(direita, 'direita').

% -----------------------------------------------------------------------------
% CENÁRIOS DE TESTE
% -----------------------------------------------------------------------------

cenario_teste(1, pico_manha,
    [
        via("Avenida Central", 3, alto, sim, esquerda),
        via("Rua das Flores", 2, medio, sim, nenhuma)
    ]).

cenario_teste(2, pico_tarde,
    [
        via("Avenida Norte", 3, alto, sim, direita),
        via("Avenida Sul", 3, alto, sim, esquerda),
        via("Rua Leste", 1, baixo, nao, nenhuma),
        via("Rua Oeste", 2, medio, sim, nenhuma)
    ]).

% -----------------------------------------------------------------------------
% LEITURA E VALIDAÇÃO
% -----------------------------------------------------------------------------

ler_texto_obrigatorio(Mensagem, Texto) :-
    format('~a', [Mensagem]),
    flush_output,
    read_line_to_string(user_input, EntradaOriginal),
    normalize_space(string(Entrada), EntradaOriginal),
    ( Entrada = "" ->
        writeln('O texto não pode ficar vazio.'),
        ler_texto_obrigatorio(Mensagem, Texto)
    ;
        Texto = Entrada
    ).

ler_inteiro_faixa(Mensagem, Minimo, Maximo, Valor) :-
    format('~a', [Mensagem]),
    flush_output,
    read_line_to_string(user_input, EntradaOriginal),
    normalize_space(string(Entrada), EntradaOriginal),
    ( catch(number_string(Numero, Entrada), _, fail),
      integer(Numero),
      between(Minimo, Maximo, Numero) ->
        Valor = Numero
    ;
        format('Digite um número inteiro entre ~d e ~d.~n',
               [Minimo, Maximo]),
        ler_inteiro_faixa(Mensagem, Minimo, Maximo, Valor)
    ).

pausar :-
    nl,
    write('Pressione ENTER para voltar ao menu...'),
    flush_output,
    read_line_to_string(user_input, _).
