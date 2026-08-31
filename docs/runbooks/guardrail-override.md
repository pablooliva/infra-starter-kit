# Runbook — guardrail override (AI apps)

A guardrail is anything in the request path that can reject a request: PII
detection, moderation, a safety classifier, a jailbreak filter.

## Decide the failure mode BEFORE launch

| Mode | Guardrail down ⇒ | Use when |
|---|---|---|
| **fail-open** | requests pass unchecked | The guardrail is advisory; availability outranks the check. Start here. |
| **fail-closed** | all requests blocked | The check is a compliance requirement. A guardrail outage is now a full outage. |

Write down which you are in, and the gate for switching. A sane gate: 30
consecutive days above 99.5% guardrail uptime **and** a tested manual override,
before moving from fail-open to fail-closed.

## Emergency override
1. Confirm the guardrail is genuinely down (`GuardrailServiceDown`, not just
   `GuardrailCircuitBreakerOpen` — the breaker only trips once traffic hits it).
2. Flip the mode env var; restart the app.
3. **Log the window**: who, when, why, and what ran unchecked. If the guardrail
   is a compliance control, this is a reportable gap.
4. Revert as soon as the service is healthy.

## Alerting requirement
You need **two** alerts, not one: the breaker tripping *and* the guardrail
service being unreachable. Only the second one fires when there is no traffic.
