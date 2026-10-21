import Foundation

extension UsageMetadataCapture {
    /// Campos tecnicos do registro que entram em `recordMetadata`: uso, modelo,
    /// identidade, contexto do cliente e do projeto. Texto de conversa e
    /// credenciais ficam de fora por nao estarem aqui.
    static let contextKeys: Set<String> = [
        "requestedEffort", "effectiveEffort", "reasoningEffort", "effort", "requestedModel", "requested_model",
        "model_requested", "resolvedModel", "servedModel", "effectiveModel", "effective_model",
        "model_effective", "wireModel", "durationMs", "firstOutputMs", "status",
        "usageStatus", "request_multiplier", "requestedServiceTier", "responseServiceTier", "assistant_message_id",
        "assistantMessageId", "message_id", "source_id", "created_at", "response_created_at",
        "started_generation_at", "reasoning_effort", "last_token_usage", "total_token_usage",
        "timestamp", "time", "started_at", "completed_at", "perTurnEffort", "thinkingDurationMs", "root_turn_id",
        "thread_token_usage", "turn_token_usage", "model_context_window", "logical_request_id", "attempt_index",
        "variant", "provider_total_tokens", "provider_id", "turn_id", "duration_ms", "raw_usage_json",
        "provider_metadata_json", "cost", "actual_cost_usd", "estimated_cost_usd", "first_seen", "last_seen",
        "api_call_count", "pricing_version", "billing_route", "session_model", "generation_model", "time_updated",
        "billing_provider", "billing_mode", "cost_status", "cost_source", "task", "ended_at",
        "session_pricing_version",
        "tierOutcome", "configuredServiceTier", "reasoningWireField", "reasoningWireValue", "spends",
        "cacheProvenance", "transportPhase", "terminalSource", "apiBlockIndex", "stop_reason", "uuid",
        "responseId", "responseModel", "sessionId", "sessionID", "session_id", "parentId",
        "model", "modelId", "model_id", "modelVersion", "model_version", "model_revision",
        "provider", "api", "system_fingerprint", "finish_reason", "response_id",
        "maxTokens", "contextWindow", "adapterDefaults", "request_header_time", "request_header_seq",
        "request_context_time", "request_context_seq", "turn", "step",
        // Contexto do cliente e do projeto (sem texto de conversa).
        "cwd", "gitBranch", "git", "version", "cli_version", "entrypoint", "sessionKind", "originator",
        "model_provider",
        "isSidechain", "userType", "advisorModel", "quotaLimits", "stopReason", "rawStopReason", "thinkingLevel",
        "agent_mode", "backend_type", "agent", "mode", "path", "finish", "providerID", "parentID",
        // OMP / MiniMax (dentro de message)
        "ttft", "duration", "isError", "errorStatus", "completedAt", "purpose", "retryRecovery", "stopDetails",
        // OpenCodex (gateway)
        "genStartMs", "lastOutputMs", "terminalStatus", "closeReason", "errorCode", "inboundProtocol",
        "admissionKind", "attempts", "routeDecision", "spend", "conversationId", "upstreamError",
        "protocolTrace", "accountLogLabel",
        // Grok e Qwen
        "prompt_index", "synthetic_reason", "agentId", "agentName", "agentRound", "agentRunId",
        "contextWindowSize", "parentUuid", "provenance", "subtype", "session_kind",
        // Copilot (assistant_usage_events)
        "time_to_first_token_ms", "inter_token_latency_ms", "output_ttft_ms", "initiator", "api_endpoint",
        "agent_id", "parent_tool_call_id", "content_filter_triggered", "total_nano_aiu", "copilot_usage_model",
        "turn_index",
        // Hermes (sessions)
        "git_branch", "end_reason", "message_count", "tool_call_count", "parent_session_id", "profile_name",
        "transport_profile", "session_source",
        // Copilot (workspace.yaml da sessao)
        "client_name",
        "apiErrorStatus", "isApiErrorMessage", "requestId"
    ]
}
