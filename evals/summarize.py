"""Write outputs/final_reply.md, outputs/transcript.md and timing.json for one run dir."""
import json, sys
out, start, end, rc = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4])
events, unparsed = [], 0
for line in open(f"{out}/transcript.jsonl"):
    try:
        events.append(json.loads(line))
    except Exception:
        unparsed += 1
result = next((e for e in reversed(events) if e.get("type") == "result"), {})
open(f"{out}/outputs/final_reply.md", "w").write(result.get("result", "") or "")
md = []
for e in events:
    msg = e.get("message") or {}
    sub = " (subagent)" if e.get("parent_tool_use_id") else ""
    for c in msg.get("content", []) if isinstance(msg.get("content"), list) else []:
        if c.get("type") == "tool_use":
            md.append(f"- **{c.get('name')}**{sub}: `{json.dumps(c.get('input'), ensure_ascii=False)[:300]}`")
        elif c.get("type") == "tool_result":
            body = c.get("content")
            if isinstance(body, list):
                body = " ".join(x.get("text", "") for x in body if isinstance(x, dict))
            md.append(f"  - result{' ERROR' if c.get('is_error') else ''}: {str(body)[:300]!r}")
open(f"{out}/outputs/transcript.md", "w").write("\n".join(md))
u = result.get("usage", {}) or {}
classes = ("input_tokens", "output_tokens", "cache_creation_input_tokens", "cache_read_input_tokens")
tok = sum(u.get(k, 0) or 0 for k in classes)
status = "capped" if rc == 124 else (result.get("subtype") or "no result") if result else f"no result (exit {rc})"
json.dump({"total_tokens": tok, "duration_ms": result.get("duration_ms", (end - start) * 1000),
           "total_duration_seconds": end - start, "cost_usd": result.get("total_cost_usd"),
           "num_turns": result.get("num_turns"), "status": status, "unparsed_lines": unparsed,
           "usage": {k: u.get(k, 0) or 0 for k in classes}}, open(f"{out}/timing.json", "w"), indent=2)
