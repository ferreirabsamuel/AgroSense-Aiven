-- regra de rega: le umidade, eto e previsao do banco e grava a decisao na avaliacao
-- uso: call avaliar_rega('HYD01');
-- criar pelo prompt de comando (o arquivo inteiro, por causa do delimiter; o utf8mb4 guarda os acentos do motivo):
--   mysql -u root -p --default-character-set=utf8mb4 agrosensea3 < sql\procedure_rega.sql
-- depois, rode o sql\perfis_acesso.sql de novo: recriar a procedure apaga o execute do perfil de coleta

drop procedure if exists avaliar_rega;
delimiter //

create procedure avaliar_rega(in p_codigo varchar(10))
begin
  declare v_estacao int;
  declare v_parametro int;
  declare v_cc, v_pm, v_gatilho, v_critica, v_chuva_min, v_fator, v_corte decimal(6,3);
  declare v_prof smallint;
  declare v_umidade decimal(6,4);
  declare v_taw, v_dr, v_gatilho_mm, v_critico_mm, v_folga, v_eto_24h, v_chuva_precisa decimal(8,2);
  declare v_eto_h decimal(10,6);   -- mm por hora: com 2 casas, 0,0479 viraria 0,05 e o prazo erraria uns 4%
  declare v_horas decimal(7,1);
  declare v_horas_gat decimal(8,1);
  declare v_estado_nome varchar(20);
  declare v_prazo_gat, v_prazo_crit, v_prev varchar(250);
  declare v_previsao int;
  declare v_inicio datetime;
  declare v_janela int default 24;
  declare v_total, v_cobrem int default 0;
  declare v_estado tinyint unsigned;
  declare v_recomendacao varchar(10);
  declare v_motivo varchar(600);

  select id_estacao into v_estacao from estacao where codigo = p_codigo;

  -- parametros em vigor: o mais recente que ja comecou a valer
  select id_parametro_solo, capacidade_campo, ponto_murcha, profundidade_mm,
         fracao_gatilho, fracao_critica, chuva_minima_mm, fator_chuva_efetiva, corte_cenarios
    into v_parametro, v_cc, v_pm, v_prof, v_gatilho, v_critica, v_chuva_min, v_fator, v_corte
    from parametro_solo
   where id_estacao = v_estacao and vigente_desde <= utc_timestamp()
   order by vigente_desde desc
   limit 1;

  -- umidade do perfil: media das 3 ultimas horas com os dois sensores
  -- a coagmet manda so 2 casas; a media de 3 horas amortece o pulo de arredondamento
  select round(avg(umidade_perfil), 3) into v_umidade
    from (select umidade_perfil from umidade_perfil_hora
           where id_estacao = v_estacao
           order by horario_utc desc limit 3) ultimas;

  if v_parametro is null or v_umidade is null then
    signal sqlstate '45000' set message_text = 'faltam parametros ou leitura de umidade dos dois sensores';
  end if;

  -- balanco hidrico, tudo em mm de agua no perfil
  set v_taw = (v_cc - v_pm) * v_prof;                    -- agua disponivel total
  set v_dr = greatest(v_cc - v_umidade, 0) * v_prof;     -- deplecao: quanto falta para a capacidade de campo
  set v_gatilho_mm = v_gatilho * v_taw;                  -- mad: alerta de rega
  set v_critico_mm = v_critica * v_taw;                  -- nivel critico
  set v_folga = v_critico_mm - v_dr;                     -- quanto ainda pode secar ate o critico

  -- eto das ultimas 24 h; horas negativas (madrugada) contam como 0
  select coalesce(sum(greatest(eto_mm, 0)), 0) into v_eto_24h
    from leitura_clima
   where id_estacao = v_estacao
     and horario_utc > (select max(horario_utc) from leitura_clima where id_estacao = v_estacao) - interval 24 hour;
  set v_eto_h = v_eto_24h / 24;

  -- horas ate o critico no ritmo atual (sem eto, o solo nao seca: fica null)
  set v_horas = if(v_eto_24h > 0, greatest(v_folga, 0) / v_eto_h, null);

  -- estado do solo pela fracao da agua util ja gasta
  select id_estado_solo, nome into v_estado, v_estado_nome
    from estado_solo
   where fracao_max >= v_dr / v_taw or fracao_max is null
   order by fracao_max is null, fracao_max
   limit 1;

  -- visao de longo prazo: projecao no ritmo atual da eto, sem chuva alem da janela da previsao (nao e previsao)
  -- acima de 7 dias (168 h) o texto diz "mais de 7 dias": o tempo muda antes disso. so o texto muda:
  -- horas_ate_critico continua gravada com o valor calculado
  set v_horas_gat = if(v_eto_24h > 0, greatest(v_gatilho_mm - v_dr, 0) / v_eto_h, null);
  set v_prazo_gat = if(v_horas_gat is null, 'a evaporação medida é zero e o solo não está secando',
      if(v_horas_gat > 168, 'no ritmo atual de evaporação e sem chuva, só chega ao gatilho depois de mais de 7 dias',
      concat('no ritmo atual de evaporação e sem chuva, chega ao gatilho em cerca de ', format(v_horas_gat, 0, 'pt_BR'),
             ' h (', format(v_horas_gat / 24, 1, 'pt_BR'), if(v_horas_gat / 24 <= 1, ' dia)', ' dias)'))));
  set v_prazo_crit = if(v_horas is null, 'sem evaporação medida não há prazo até o nível crítico',
      if(v_horas > 168, 'sem chuva, só chega ao nível crítico depois de mais de 7 dias',
      concat('sem chuva, em cerca de ', format(v_horas, 0, 'pt_BR'), ' h (',
             format(v_horas / 24, 1, 'pt_BR'), if(v_horas / 24 <= 1, ' dia)', ' dias)'),
             ' o solo chega ao nível crítico')));

  -- chuva bruta aproximada que traria o solo abaixo do gatilho (so para o texto do motivo)
  set v_chuva_precisa = greatest((v_dr + v_eto_24h - v_gatilho_mm) / v_fator + v_chuva_min, v_chuva_min);

  -- previsao mais recente, com o tamanho da janela dela (horas_janela), que vai para o texto do motivo
  select id_previsao_quando, inicio_janela_utc, horas_janela into v_previsao, v_inicio, v_janela
    from previsao_quando
   where id_estacao = v_estacao
   order by buscada_em desc
   limit 1;

  -- um cenario cobre se, em alguma hora h (antes do nivel critico):
  --   dr + evaporacao ate h - chuva efetiva acumulada < gatilho
  --   chuva efetiva = (chuva acumulada - minimo) * fator, entre 0 e dr
  select count(*), coalesce(sum(cobre), 0) into v_total, v_cobrem
    from (
      select cenario,
             max(
               (v_dr + v_eto_h * timestampdiff(hour, v_inicio, horario_utc)
                 - least(greatest((acumulada - v_chuva_min) * v_fator, 0), v_dr)) < v_gatilho_mm
               and (v_horas is null or timestampdiff(hour, v_inicio, horario_utc) <= v_horas)
             ) as cobre
        from (
          select cenario, horario_utc,
                 sum(coalesce(chuva_mm, 0)) over (partition by cenario order by horario_utc) as acumulada
            from previsao_dados
           where id_previsao_quando = v_previsao
        ) por_hora
       group by cenario
    ) por_cenario;

  -- decisao; o motivo e texto para gente ler: situacao do solo, prazo (longo prazo) e o que a previsao traz
  set v_prev = if(v_total = 0, 'não há previsão de chuva disponível',
      concat(if(v_cobrem = 0, concat('nenhum dos ', v_total, ' cenários traz chuva suficiente ('),
                concat('só ', v_cobrem, ' de ', v_total, ' cenários trazem chuva suficiente (')),
             format(v_chuva_precisa, 2, 'pt_BR'), ' mm ou mais) a tempo, nas próximas ', v_janela, ' h'));
  if v_dr < v_gatilho_mm then
    set v_recomendacao = 'nao regar';
    set v_motivo = concat('solo ', v_estado_nome, ': faltam ', format(v_gatilho_mm - v_dr, 2, 'pt_BR'),
                          ' mm até o gatilho; ', v_prazo_gat,
                          '; por isso não irrigar agora');
  elseif v_folga <= 0 then
    set v_recomendacao = 'regar';
    set v_motivo = concat('solo ', v_estado_nome, ': já passou do nível crítico (depleção de ',
                          format(v_dr, 2, 'pt_BR'), ' mm; crítico em ', format(v_critico_mm, 2, 'pt_BR'),
                          ' mm). As plantas já correm risco de falta de água; irrigar agora');
  elseif v_total > 0 and v_cobrem / v_total >= v_corte then
    set v_recomendacao = 'aguardar';
    set v_motivo = concat('solo ', v_estado_nome, ': ', v_cobrem, ' de ', v_total,
                          ' cenários trazem cerca de ', format(v_chuva_precisa, 2, 'pt_BR'),
                          ' mm ou mais a tempo; ', v_prazo_crit,
                          '. A chuva deve cobrir a necessidade do solo; por isso não irrigar agora, aguardar a chuva');
  else
    set v_recomendacao = 'regar';
    set v_motivo = concat('solo ', v_estado_nome, ': ', v_prazo_crit,
                          if(v_horas is null, '', ' e as plantas passam a correr risco de falta de água'),
                          '; ', v_prev, '; por isso irrigar');
  end if;
  set v_motivo = left(v_motivo, 255);

  insert into avaliacao (id_estacao, id_parametro_solo, id_previsao_quando, id_estado_solo, avaliado_em,
                         umidade_perfil, deplecao_mm, gatilho_mm, folga_mm, eto_24h_mm, horas_ate_critico,
                         cenarios_total, cenarios_cobrem, recomendacao, motivo)
  values (v_estacao, v_parametro, v_previsao, v_estado, utc_timestamp(),
          v_umidade, v_dr, v_gatilho_mm, v_folga, v_eto_24h, v_horas,
          v_total, v_cobrem, v_recomendacao, v_motivo);

  select a.avaliado_em, e.nome as estado, a.umidade_perfil, a.deplecao_mm, a.gatilho_mm, a.folga_mm,
         a.eto_24h_mm, a.horas_ate_critico, a.cenarios_cobrem, a.cenarios_total, a.recomendacao, a.motivo
    from avaliacao a
    join estado_solo e on e.id_estado_solo = a.id_estado_solo
   where a.id_avaliacao = last_insert_id();
end //

delimiter ;
