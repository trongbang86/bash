import os, json, urllib.request, ssl, sys

instructions = os.environ.get("CL1_INSTRUCTIONS", "")
history = os.environ.get("CL1_HISTORY", "")
clipboard = os.environ.get("CL1_CLIPBOARD", "")
request_text = os.environ.get("CL1_REQUEST", "")
base_url = os.environ.get("CL1_BASE_URL", "")
auth_token = os.environ.get("CL1_AUTH_TOKEN", "")
model = os.environ.get("CL1_MODEL", "")

clipboard_section = (
    "<clipboard description=\"user copied this to clipboard before asking \u2014 treat as context\">\n"
    + clipboard +
    "\n</clipboard>\n"
) if clipboard.strip() else ""

prompt = (
    "<instructions>\n" + instructions + "\n</instructions>\n\n"
    "<context>\n"
    "<terminal_history>\n" + history + "\n</terminal_history>\n\n"
    + clipboard_section +
    "</context>\n\n"
    "<request>\n" + request_text + "\n</request>\n\n"
    "IMPORTANT: No Bash tool. No file system. All context is already embedded above \u2014 "
    "do not reference external paths. "
    "Output ONLY these two lines to stdout (no code block wrapper):\n"
    "code=<action>\n"
    "content=<message>"
)

payload = json.dumps({
    "model": model,
    "max_tokens": 1024,
    "messages": [{"role": "user", "content": prompt}]
}).encode()

req = urllib.request.Request(
    base_url + "/v1/messages",
    data=payload,
    headers={
        "Content-Type": "application/json",
        "Authorization": "Bearer " + auth_token,
        "x-portkey-provider": "anthropic",
        "anthropic-version": "2023-06-01",
    },
    method="POST"
)

ctx = ssl.create_default_context()
ctx.check_hostname = False
ctx.verify_mode = ssl.CERT_NONE

try:
    with urllib.request.urlopen(req, context=ctx, timeout=30) as resp:
        data = json.loads(resp.read())
        for block in data.get("content", []):
            if block.get("type") == "text":
                print(block["text"], end="")
except urllib.error.HTTPError as e:
    body = e.read().decode()
    print("[cl1 error] HTTP " + str(e.code) + ": " + body, file=sys.stderr)
    sys.exit(1)
except Exception as e:
    print("[cl1 error] " + str(e), file=sys.stderr)
    sys.exit(1)
