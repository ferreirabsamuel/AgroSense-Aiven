# Modelo lógico do AgroSense AI

O modelo abaixo representa as 13 tabelas do esquema atual: 12 operacionais e `usuarios`, usada para autenticação.

```mermaid
erDiagram
    ESTACAO {
        int id_estacao PK
        varchar codigo UK
        varchar nome
        decimal latitude
        decimal longitude
        varchar fuso_utc
    }
    SENSOR {
        int id_sensor PK
        int id_estacao FK
        tinyint profundidade_solo
    }
    LEITURA_SOLO {
        int id_leitura_solo PK
        int id_sensor FK
        decimal umidade_solo
        decimal condutividade
        decimal temperatura_solo
        datetime horario_utc
    }
    LEITURA_CLIMA {
        int id_leitura_clima PK
        int id_estacao FK
        datetime horario_utc
        decimal chuva_mm
        decimal eto_mm
    }
    CLIMA_DIARIO {
        int id_clima_diario PK
        int id_estacao FK
        date data
        decimal temp_media_c
        decimal temp_max_c
        decimal temp_min_c
        decimal umid_max_pct
        decimal umid_min_pct
        decimal chuva_mm
        decimal eto_mm
    }
    PREVISAO_QUANDO {
        int id_previsao_quando PK
        int id_estacao FK
        datetime buscada_em
        varchar modelo
        datetime inicio_janela_utc
        tinyint horas_janela
    }
    PREVISAO_DADOS {
        int id_previsao_dados PK
        int id_previsao_quando FK
        tinyint cenario
        datetime horario_utc
        decimal chuva_mm
    }
    ESTADO_SOLO {
        tinyint id_estado_solo PK
        varchar nome UK
        decimal fracao_max
    }
    PARAMETRO_SOLO {
        int id_parametro_solo PK
        int id_estacao FK
        datetime vigente_desde
        decimal capacidade_campo
        decimal ponto_murcha
        smallint profundidade_mm
        decimal fracao_gatilho
        decimal fracao_critica
        decimal chuva_minima_mm
        decimal fator_chuva_efetiva
        decimal corte_cenarios
    }
    PRAGA {
        int id_praga PK
        varchar nome_comum
        varchar nome_cientifico UK
        varchar tipo
    }
    OBSERVACAO_PRAGA {
        int id_observacao PK
        int id_estacao FK
        int id_praga FK
        date observado_em
        varchar estagio
        int quantidade
        varchar origem
        varchar nota
        datetime registrado_em
    }
    AVALIACAO {
        int id_avaliacao PK
        int id_estacao FK
        int id_parametro_solo FK
        int id_previsao_quando FK
        tinyint id_estado_solo FK
        datetime avaliado_em
        decimal umidade_perfil
        decimal deplecao_mm
        decimal gatilho_mm
        decimal folga_mm
        decimal eto_24h_mm
        decimal horas_ate_critico
        tinyint cenarios_total
        tinyint cenarios_cobrem
        varchar recomendacao
        varchar motivo
    }
    USUARIOS {
        int id PK
        varchar nome
        varchar email UK
        varchar senha_hash
        varchar perfil
        boolean ativo
        timestamp criado_em
        timestamp ultimo_login
    }

    ESTACAO ||--o{ SENSOR : possui
    SENSOR ||--o{ LEITURA_SOLO : registra
    ESTACAO ||--o{ LEITURA_CLIMA : recebe
    ESTACAO ||--o{ CLIMA_DIARIO : resume
    ESTACAO ||--o{ PREVISAO_QUANDO : recebe
    PREVISAO_QUANDO ||--o{ PREVISAO_DADOS : contem
    ESTACAO ||--o{ PARAMETRO_SOLO : configura
    ESTACAO ||--o{ OBSERVACAO_PRAGA : registra
    PRAGA ||--o{ OBSERVACAO_PRAGA : identifica
    ESTACAO ||--o{ AVALIACAO : avaliada
    PARAMETRO_SOLO ||--o{ AVALIACAO : utiliza
    PREVISAO_QUANDO o|--o{ AVALIACAO : considera
    ESTADO_SOLO ||--o{ AVALIACAO : classifica
```

`USUARIOS` não possui relacionamento por chave estrangeira com as tabelas operacionais. As senhas são armazenadas como hash bcrypt.

- O esquema das tabelas, chaves, restrições e índices está em [`sql/tabelas.sql`](../sql/tabelas.sql) e [`sql/schema.sql`](../sql/schema.sql).
- As duas views estão em [`sql/views_dados.sql`](../sql/views_dados.sql), e a regra de irrigação está em [`sql/procedure_rega.sql`](../sql/procedure_rega.sql).
