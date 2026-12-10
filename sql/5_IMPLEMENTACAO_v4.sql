/* =========================================================
   1. Configuração SQLite
   ========================================================= */

PRAGMA journal_mode = WAL;
PRAGMA cache_size = -2000;
PRAGMA busy_timeout = 5000;
PRAGMA synchronous = NORMAL;
PRAGMA mmap_size = 134217728;
PRAGMA journal_size_limit = 27103364;
PRAGMA foreign_keys = ON;


/* =========================================================
   2. Entidades existentes
   ========================================================= */

CREATE TABLE IF NOT EXISTS Cliente (
    NIF             TEXT PRIMARY KEY NOT NULL,
    Nome            TEXT NOT NULL,
    Morada          TEXT,
    CodigoPostal    TEXT,
    Localidade      TEXT,
    Area            TEXT,
    Zona            TEXT,

    CHECK (length(trim(NIF)) > 0),
    CHECK (length(trim(Nome)) > 0)
);

CREATE TABLE IF NOT EXISTS Equipamento (
    ID              INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL,
    NumeroSerie     TEXT NOT NULL UNIQUE,

    CHECK (length(trim(NumeroSerie)) > 0)
);

CREATE TABLE IF NOT EXISTS PropriedadeEquipamento (
    ID              INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL,
    Equipamento_ID  INTEGER NOT NULL,
    Cliente_NIF     TEXT NOT NULL,
    DataInicio      TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    DataFim         TIMESTAMP,

    FOREIGN KEY (Equipamento_ID)
        REFERENCES Equipamento(ID) ON DELETE CASCADE,

    FOREIGN KEY (Cliente_NIF)
        REFERENCES Cliente(NIF) ON DELETE CASCADE,

    CHECK (DataFim IS NULL OR DataFim > DataInicio)
);

CREATE INDEX IF NOT EXISTS IX_Propriedade_Equipamento_Datas
    ON PropriedadeEquipamento (Equipamento_ID, DataInicio, DataFim);

CREATE INDEX IF NOT EXISTS IX_Propriedade_Cliente_Datas
    ON PropriedadeEquipamento (Cliente_NIF, DataInicio, DataFim);

CREATE TABLE IF NOT EXISTS Temperatura (
    ID              INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL,
    Equipamento_ID  INTEGER NOT NULL,
    DataHora        TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    Temp0           REAL,
    Temp1           REAL,
    Temp2           REAL,

    FOREIGN KEY (Equipamento_ID)
        REFERENCES Equipamento(ID) ON DELETE CASCADE,

    CHECK (Temp0 IS NOT NULL OR Temp1 IS NOT NULL OR Temp2 IS NOT NULL)
);

CREATE INDEX IF NOT EXISTS IX_Temperatura_Equipamento_Data
    ON Temperatura (Equipamento_ID, DataHora);

CREATE TABLE IF NOT EXISTS limites_sensores (
    Sensor_tipo     TEXT PRIMARY KEY,
    Min_val         REAL NOT NULL,
    Max_val         REAL NOT NULL,

    CHECK (Sensor_tipo IN ('temp0', 'temp1', 'temp2')),
    CHECK (Max_val > Min_val)
);

CREATE TABLE IF NOT EXISTS alertas_sensores (
    id              INTEGER PRIMARY KEY AUTOINCREMENT,
    Equipamento_ID  INTEGER NOT NULL,
    Sensor_tipo     TEXT NOT NULL,
    Leitura         REAL NOT NULL,
    DataHora        TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    Mensagem        TEXT,

    FOREIGN KEY (Equipamento_ID)
        REFERENCES Equipamento(ID) ON DELETE CASCADE,

    FOREIGN KEY (Sensor_tipo)
        REFERENCES limites_sensores(Sensor_tipo)
);

CREATE INDEX IF NOT EXISTS IX_Alertas_Equipamento_Data
    ON alertas_sensores (Equipamento_ID, DataHora);

CREATE INDEX IF NOT EXISTS IX_Alertas_Sensor_Data
    ON alertas_sensores (Sensor_tipo, DataHora);


/* =========================================================
   3. Limites específicos por equipamento — opcionais
   A regra específica prevalece sobre limites_sensores.
   ========================================================= */

CREATE TABLE IF NOT EXISTS limites_sensores_equipamento (
    Equipamento_ID  INTEGER NOT NULL,
    Sensor_tipo     TEXT NOT NULL,
    Min_val         REAL NOT NULL,
    Max_val         REAL NOT NULL,
    Histerese       REAL NOT NULL DEFAULT 0,

    PRIMARY KEY (Equipamento_ID, Sensor_tipo),

    FOREIGN KEY (Equipamento_ID)
        REFERENCES Equipamento(ID) ON DELETE CASCADE,

    FOREIGN KEY (Sensor_tipo)
        REFERENCES limites_sensores(Sensor_tipo),

    CHECK (Max_val > Min_val),
    CHECK (Histerese >= 0)
);


/* =========================================================
   4. Assistentes, grupos e respectivas associações
   ========================================================= */

CREATE TABLE IF NOT EXISTS Assistente (
    ID              INTEGER PRIMARY KEY AUTOINCREMENT,
    Nome            TEXT NOT NULL,
    Email           TEXT NOT NULL UNIQUE,
    Ativo           INTEGER NOT NULL DEFAULT 1,

    CHECK (length(trim(Nome)) > 0),
    CHECK (Ativo IN (0, 1))
);

CREATE TABLE IF NOT EXISTS GrupoManutencao (
    ID              INTEGER PRIMARY KEY AUTOINCREMENT,
    Nome            TEXT NOT NULL,
    Ativo           INTEGER NOT NULL DEFAULT 1,

    CHECK (length(trim(Nome)) > 0),
    CHECK (Ativo IN (0, 1))
);

CREATE TABLE IF NOT EXISTS AssistenteGrupo (
    Assistente_ID   INTEGER NOT NULL,
    Grupo_ID        INTEGER NOT NULL,
    Ativo           INTEGER NOT NULL DEFAULT 1,

    PRIMARY KEY (Assistente_ID, Grupo_ID),

    FOREIGN KEY (Assistente_ID)
        REFERENCES Assistente(ID) ON DELETE CASCADE,

    FOREIGN KEY (Grupo_ID)
        REFERENCES GrupoManutencao(ID) ON DELETE CASCADE,

    CHECK (Ativo IN (0, 1))
);

CREATE INDEX IF NOT EXISTS IX_AssistenteGrupo_Grupo_Ativo
    ON AssistenteGrupo (Grupo_ID, Ativo);


/* =========================================================
   5. Instalações móveis e tokens FCM
   Um assistente pode ter várias instalações.
   ========================================================= */

CREATE TABLE IF NOT EXISTS DispositivoAssistente (
    ID              INTEGER PRIMARY KEY AUTOINCREMENT,
    Assistente_ID   INTEGER NOT NULL,
    FCM_Token       TEXT NOT NULL UNIQUE,
    Plataforma      TEXT NOT NULL,
    Ativo           INTEGER NOT NULL DEFAULT 1,
    AtualizadoEm    TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,

    FOREIGN KEY (Assistente_ID)
        REFERENCES Assistente(ID) ON DELETE CASCADE,

    CHECK (length(trim(FCM_Token)) > 0),
    CHECK (Plataforma IN ('android', 'ios', 'web')),
    CHECK (Ativo IN (0, 1))
);

CREATE INDEX IF NOT EXISTS IX_DispositivoAssistente_Assistente_Ativo
    ON DispositivoAssistente (Assistente_ID, Ativo);


/* =========================================================
   6. Subscrições por grupo ou directamente por assistente
   Só um destinatário e só um âmbito por subscrição.
   ========================================================= */

CREATE TABLE IF NOT EXISTS SubscricaoAlerta (
    ID              INTEGER PRIMARY KEY AUTOINCREMENT,

    Grupo_ID        INTEGER,
    Assistente_ID   INTEGER,

    Equipamento_ID  INTEGER,
    Cliente_NIF     TEXT,
    Localidade      TEXT COLLATE NOCASE,
    Area            TEXT COLLATE NOCASE,
    Zona            TEXT COLLATE NOCASE,

    Ativa           INTEGER NOT NULL DEFAULT 1,
    CriadaEm        TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,

    FOREIGN KEY (Grupo_ID)
        REFERENCES GrupoManutencao(ID) ON DELETE CASCADE,

    FOREIGN KEY (Assistente_ID)
        REFERENCES Assistente(ID) ON DELETE CASCADE,

    FOREIGN KEY (Equipamento_ID)
        REFERENCES Equipamento(ID) ON DELETE CASCADE,

    FOREIGN KEY (Cliente_NIF)
        REFERENCES Cliente(NIF) ON DELETE CASCADE,

    CHECK (
        (Grupo_ID IS NOT NULL AND Assistente_ID IS NULL)
        OR
        (Grupo_ID IS NULL AND Assistente_ID IS NOT NULL)
    ),

    CHECK (
        (Equipamento_ID IS NOT NULL
            AND Cliente_NIF IS NULL
            AND Localidade IS NULL
            AND Area IS NULL
            AND Zona IS NULL)
        OR
        (Equipamento_ID IS NULL
            AND Cliente_NIF IS NOT NULL
            AND Localidade IS NULL
            AND Area IS NULL
            AND Zona IS NULL)
        OR
        (Equipamento_ID IS NULL
            AND Cliente_NIF IS NULL
            AND Localidade IS NOT NULL
            AND Area IS NULL
            AND Zona IS NULL)
        OR
        (Equipamento_ID IS NULL
            AND Cliente_NIF IS NULL
            AND Localidade IS NULL
            AND Area IS NOT NULL
            AND Zona IS NULL)
        OR
        (Equipamento_ID IS NULL
            AND Cliente_NIF IS NULL
            AND Localidade IS NULL
            AND Area IS NULL
            AND Zona IS NOT NULL)
    ),

    CHECK (Localidade IS NULL OR length(trim(Localidade)) > 0),
    CHECK (Area IS NULL OR length(trim(Area)) > 0),
    CHECK (Zona IS NULL OR length(trim(Zona)) > 0),
    CHECK (Ativa IN (0, 1))
);

/* Evitar subscrições duplicadas do mesmo grupo para o mesmo âmbito. */

CREATE UNIQUE INDEX IF NOT EXISTS UX_Sub_Grupo_Equipamento
    ON SubscricaoAlerta (Grupo_ID, Equipamento_ID)
    WHERE Grupo_ID IS NOT NULL AND Equipamento_ID IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS UX_Sub_Grupo_Cliente
    ON SubscricaoAlerta (Grupo_ID, Cliente_NIF)
    WHERE Grupo_ID IS NOT NULL AND Cliente_NIF IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS UX_Sub_Grupo_Localidade
    ON SubscricaoAlerta (Grupo_ID, Localidade COLLATE NOCASE)
    WHERE Grupo_ID IS NOT NULL AND Localidade IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS UX_Sub_Grupo_Area
    ON SubscricaoAlerta (Grupo_ID, Area COLLATE NOCASE)
    WHERE Grupo_ID IS NOT NULL AND Area IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS UX_Sub_Grupo_Zona
    ON SubscricaoAlerta (Grupo_ID, Zona COLLATE NOCASE)
    WHERE Grupo_ID IS NOT NULL AND Zona IS NOT NULL;

/* Evitar subscrições directas duplicadas do mesmo assistente. */

CREATE UNIQUE INDEX IF NOT EXISTS UX_Sub_Assistente_Equipamento
    ON SubscricaoAlerta (Assistente_ID, Equipamento_ID)
    WHERE Assistente_ID IS NOT NULL AND Equipamento_ID IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS UX_Sub_Assistente_Cliente
    ON SubscricaoAlerta (Assistente_ID, Cliente_NIF)
    WHERE Assistente_ID IS NOT NULL AND Cliente_NIF IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS UX_Sub_Assistente_Localidade
    ON SubscricaoAlerta (Assistente_ID, Localidade COLLATE NOCASE)
    WHERE Assistente_ID IS NOT NULL AND Localidade IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS UX_Sub_Assistente_Area
    ON SubscricaoAlerta (Assistente_ID, Area COLLATE NOCASE)
    WHERE Assistente_ID IS NOT NULL AND Area IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS UX_Sub_Assistente_Zona
    ON SubscricaoAlerta (Assistente_ID, Zona COLLATE NOCASE)
    WHERE Assistente_ID IS NOT NULL AND Zona IS NOT NULL;

/* Índices para localizar rapidamente subscrições activas. */

CREATE INDEX IF NOT EXISTS IX_Sub_Equipamento_Ativa
    ON SubscricaoAlerta (Equipamento_ID, Ativa);

CREATE INDEX IF NOT EXISTS IX_Sub_Cliente_Ativa
    ON SubscricaoAlerta (Cliente_NIF, Ativa);

CREATE INDEX IF NOT EXISTS IX_Sub_Localidade_Ativa
    ON SubscricaoAlerta (Localidade COLLATE NOCASE, Ativa);

CREATE INDEX IF NOT EXISTS IX_Sub_Area_Ativa
    ON SubscricaoAlerta (Area COLLATE NOCASE, Ativa);

CREATE INDEX IF NOT EXISTS IX_Sub_Zona_Ativa
    ON SubscricaoAlerta (Zona COLLATE NOCASE, Ativa);


/* =========================================================
   7. Fila de entrega de alertas
   Uma entrega por alerta e por instalação.
   ========================================================= */

CREATE TABLE IF NOT EXISTS EntregaAlerta (
    ID                  INTEGER PRIMARY KEY AUTOINCREMENT,
    Alerta_ID           INTEGER NOT NULL,
    Dispositivo_ID      INTEGER NOT NULL,

    Estado              TEXT NOT NULL DEFAULT 'pendente',
    Tentativas          INTEGER NOT NULL DEFAULT 0,
    ProximaTentativaEm  TIMESTAMP,
    FCM_Message_ID      TEXT,
    UltimoErro          TEXT,
    CriadaEm            TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    EnviadaEm           TIMESTAMP,

    FOREIGN KEY (Alerta_ID)
        REFERENCES alertas_sensores(id) ON DELETE CASCADE,

    FOREIGN KEY (Dispositivo_ID)
        REFERENCES DispositivoAssistente(ID) ON DELETE CASCADE,

    UNIQUE (Alerta_ID, Dispositivo_ID),

    CHECK (Estado IN ('pendente', 'enviada', 'falhada', 'ignorada')),
    CHECK (Tentativas >= 0)
);

CREATE INDEX IF NOT EXISTS IX_EntregaAlerta_Fila
    ON EntregaAlerta (Estado, ProximaTentativaEm, CriadaEm);


/* =========================================================
   8. Vista de clientes e equipamentos
   Mantém a regra de propriedade activa do esquema original.
   ========================================================= */

CREATE VIEW IF NOT EXISTS ClienteEquipamentoView AS
SELECT
    c.NIF,
    c.Nome AS NomeCliente,
    e.ID AS EquipamentoID,
    e.NumeroSerie,
    pe.DataInicio AS DataInicioPropriedade,
    pe.DataFim AS DataFimPropriedade
FROM Cliente c
JOIN PropriedadeEquipamento pe
  ON pe.Cliente_NIF = c.NIF
JOIN Equipamento e
  ON e.ID = pe.Equipamento_ID
WHERE pe.DataFim IS NULL
   OR pe.DataFim > CURRENT_TIMESTAMP;


/* =========================================================
   9. Limites globais iniciais — exemplos
   ========================================================= */

INSERT OR IGNORE INTO limites_sensores
    (Sensor_tipo, Min_val, Max_val)
VALUES
    ('temp0', -28.0, -18.0),
    ('temp1', -20.0, -10.0),
    ('temp2',   0.0,  50.0);

