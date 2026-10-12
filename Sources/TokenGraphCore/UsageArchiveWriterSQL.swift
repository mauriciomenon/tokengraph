import Foundation

extension UsageArchiveWriter {
    static let retiredSourceOverlapSQL = """
        SELECT 1 FROM usage_events AS retired INDEXED BY usage_tool_date
        JOIN usage_events AS target ON target.event_key=retired.superseded_by
        WHERE retired.tool=?1 AND retired.event_date=?2 AND retired.fingerprint=?3
          AND retired.tool IN ('devin','minimax') AND retired.source_event_id IS NOT NULL
          AND target.tool=retired.tool AND target.source_event_id IS NOT NULL
          AND target.superseded_by IS NULL AND target.source_event_id!=retired.source_event_id
          AND target.input_tokens=retired.input_tokens AND target.output_tokens=retired.output_tokens
          AND target.cache_tokens=retired.cache_tokens AND target.total_tokens=retired.total_tokens
          AND length(json_extract(target.metadata_json,'$.sessionID'))>0
          AND instr(target.source_event_id,json_extract(target.metadata_json,'$.sessionID') || ':message:')=1
          AND length(target.source_event_id)>length(json_extract(target.metadata_json,'$.sessionID'))+9
          AND NOT EXISTS(SELECT 1 FROM json_each(retired.metadata_json) AS previous
            WHERE previous.key IN ('sessionID','threadID','turnID','requestID')
              AND previous.type!='null' AND json_extract(?4,'$.' || previous.key) IS NOT NULL
              AND previous.value IS NOT json_extract(?4,'$.' || previous.key))
          AND NOT EXISTS(SELECT 1 FROM json_each(target.metadata_json) AS previous
            WHERE previous.key IN ('sessionID','threadID','turnID','requestID')
              AND previous.type!='null' AND json_extract(?4,'$.' || previous.key) IS NOT NULL
              AND previous.value IS NOT json_extract(?4,'$.' || previous.key))
        LIMIT 1
        """

    static let nativeCandidateSQL = """
        SELECT \(UsageArchive.eventColumns),event_key,active_order FROM usage_events
        WHERE tool=?1 AND fingerprint=?2 AND source_event_id IS NULL
          AND ((?10 AND legacy_import IS NOT NULL) OR superseded_by IS NULL OR (tool='cursor'
            AND superseded_by GLOB 'unverified-cursor-export:*'
            AND json_extract(?9,'$.sourcePath')='\(CursorLoader.exportSourcePath)'
            AND json_extract(?9,'$.eventDateField')='Date'
            AND json_extract(?9,'$.timePrecision')='event'
            AND json_valid(COALESCE(json_extract(?9,'$.sourceUsageJSON'),json_extract(?9,'$.rawUsageJSON')))
            AND json_type(COALESCE(json_extract(?9,'$.sourceUsageJSON'),json_extract(?9,'$.rawUsageJSON')),'$.Date')='text'))
          AND (?3 OR legacy_import IS NULL)
          AND (?11 OR NOT EXISTS(SELECT 1 FROM current_keys WHERE current_keys.event_key=usage_events.event_key))
          AND NOT EXISTS(SELECT 1 FROM usage_events AS identified
            WHERE identified.event_key=?4)
          AND (active_order,event_key)>(?5,?6)
          AND NOT EXISTS(SELECT 1 FROM json_each(usage_events.metadata_json) AS previous
            WHERE previous.key IN ('sourcePath','sessionID','threadID','turnID','requestID')
              AND (?10=0 OR previous.key!='sourcePath')
              AND previous.type!='null' AND json_extract(?7,'$.' || previous.key) IS NOT NULL
              AND previous.value IS NOT json_extract(?8,'$.' || previous.key))
        ORDER BY active_order,event_key LIMIT 1
        """

    /// Outra importacao legada da mesma linha (o app gravava o cache em dois
    /// lugares) nao traz prova nova: nao reativa linha aposentada por
    /// sobreposicao nao comprovada. Leitura das fontes atuais ainda pode.
    static let reimportedUncertain = """
        (excluded.legacy_import IS NOT NULL
          AND usage_events.superseded_by GLOB 'unverified-legacy-overlap:*')
        """

    static let mergedMetadata = """
        CASE WHEN excluded.tool IN ('pi','dsh') AND json_extract(excluded.metadata_json,'$.modelOrigin')='selected'
          AND json_extract(excluded.metadata_json,'$.effectiveModel') IS NULL
        THEN CASE WHEN json_valid(json_extract(usage_events.metadata_json,'$.rawUsageJSON'))
          AND EXISTS(SELECT 1 FROM json_each(json_extract(usage_events.metadata_json,'$.rawUsageJSON'),
            '$.recordMetadata') AS previous
            WHERE previous.key IN ('responseModel','servedModel','effectiveModel','effective_model',
              'model_effective','resolvedModel') AND previous.type='text'
              AND previous.value=json_extract(usage_events.metadata_json,'$.effectiveModel'))
          THEN json_set((\(mergedUsageMetadata)),'$.modelOrigin','reported')
          ELSE json_remove((\(mergedUsageMetadata)),'$.effectiveModel') END
        WHEN json_extract(usage_events.metadata_json,'$.requestedModel') IS NOT NULL
          AND json_extract(excluded.metadata_json,'$.sessionModel') IS NOT NULL
          AND json_extract(excluded.metadata_json,'$.requestedModel') IS NULL
        THEN json_patch((\(mergedUsageMetadata)),json_object('requestedModel',
          tg_requested_model(usage_events.metadata_json,excluded.metadata_json)))
        ELSE (\(mergedUsageMetadata)) END
        """

    private static let mergedUsageMetadata = """
        CASE WHEN excluded.metadata_json IS NULL THEN usage_events.metadata_json
        WHEN usage_events.metadata_json IS excluded.metadata_json THEN usage_events.metadata_json
        WHEN json_extract(usage_events.metadata_json,'$.rawUsageJSON')
          IS json_extract(excluded.metadata_json,'$.rawUsageJSON')
        THEN json_patch(COALESCE(usage_events.metadata_json,'{}'),excluded.metadata_json)
        WHEN json_valid(json_extract(usage_events.metadata_json,'$.rawUsageJSON'))
          AND json_valid(json_extract(excluded.metadata_json,'$.rawUsageJSON'))
        THEN json_set(json_patch(COALESCE(usage_events.metadata_json,'{}'),excluded.metadata_json),
            '$.sourceUsageJSON',COALESCE(json_extract(excluded.metadata_json,'$.sourceUsageJSON'),
              json_extract(excluded.metadata_json,'$.rawUsageJSON')),
            '$.rawUsageJSON',tg_raw_usage_merge(json_extract(usage_events.metadata_json,'$.rawUsageJSON'),
            json_extract(excluded.metadata_json,'$.rawUsageJSON')) || '')
        ELSE json_patch(COALESCE(usage_events.metadata_json,'{}'),excluded.metadata_json) END
        """

    var insertionSQL: String {
        let clearLegacy = modernRepresentation ? "NULL" : "usage_events.legacy_import"
        let restoreCursor = """
            (\(latest && legacyImport == nil ? 1 : 0)=1 AND excluded.tool='cursor'
              AND usage_events.superseded_by GLOB 'unverified-cursor-export:*'
              AND json_extract(excluded.metadata_json,'$.sourcePath')='\(CursorLoader.exportSourcePath)'
              AND json_extract(excluded.metadata_json,'$.eventDateField')='Date'
              AND json_extract(excluded.metadata_json,'$.timePrecision')='event'
              AND json_valid(COALESCE(json_extract(excluded.metadata_json,'$.sourceUsageJSON'),json_extract(excluded.metadata_json,'$.rawUsageJSON')))
              AND json_type(COALESCE(json_extract(excluded.metadata_json,'$.sourceUsageJSON'),json_extract(excluded.metadata_json,'$.rawUsageJSON')),'$.Date')='text')
            """
        return """
            INSERT INTO usage_events(event_key,fingerprint,event_date,tool,model,input_tokens,output_tokens,
              cache_tokens,total_tokens,provider,qualified_model,model_fallback,source_event_id,
              metadata_json,active_generation,active_order,reference_date,legacy_import,legacy_scope)
            VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
            ON CONFLICT(event_key) DO UPDATE SET
              fingerprint=excluded.fingerprint,event_date=excluded.event_date,
              reference_date=excluded.reference_date,model=excluded.model,
              input_tokens=excluded.input_tokens,output_tokens=excluded.output_tokens,
              cache_tokens=excluded.cache_tokens,total_tokens=excluded.total_tokens,
              provider=COALESCE(excluded.provider,usage_events.provider),source_event_id=excluded.source_event_id,
              qualified_model=COALESCE(excluded.qualified_model,usage_events.qualified_model),
              model_fallback=COALESCE(excluded.model_fallback,usage_events.model_fallback),
              metadata_json=(\(Self.mergedMetadata)),
              legacy_import=CASE WHEN \(Self.reimportedUncertain) THEN usage_events.legacy_import
                ELSE \(clearLegacy) END,
              legacy_scope=COALESCE(excluded.legacy_scope,usage_events.legacy_scope),
              active_generation=excluded.active_generation,active_order=excluded.active_order,
              superseded_by=CASE WHEN (\(modernRepresentation ? 1 : 0)=1 AND usage_events.legacy_import IS NOT NULL
                  AND NOT \(Self.reimportedUncertain))
                OR json_extract(excluded.metadata_json,'$.reconciledResidual')=1
                OR \(restoreCursor)
                THEN NULL ELSE usage_events.superseded_by END
            WHERE ? AND (usage_events.fingerprint != excluded.fingerprint
              OR usage_events.model IS NOT excluded.model
              OR (excluded.provider IS NOT NULL AND usage_events.provider IS NOT excluded.provider)
              OR (excluded.qualified_model IS NOT NULL
                AND usage_events.qualified_model IS NOT excluded.qualified_model)
              OR (excluded.model_fallback IS NOT NULL
                AND usage_events.model_fallback IS NOT excluded.model_fallback)
              OR usage_events.source_event_id IS NOT excluded.source_event_id
              OR usage_events.metadata_json IS NOT (\(Self.mergedMetadata))
              OR usage_events.active_generation != excluded.active_generation
              OR usage_events.active_order != excluded.active_order
              OR (\(modernRepresentation ? 1 : 0)=1 AND usage_events.legacy_import IS NOT NULL)
              OR \(restoreCursor)
              OR (json_extract(excluded.metadata_json,'$.reconciledResidual')=1
                AND usage_events.superseded_by IS NOT NULL))
            RETURNING \(UsageArchive.eventColumns)
            """
    }
}
