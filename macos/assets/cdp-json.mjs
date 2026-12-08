export const CDP_JSON_LIMITS = Object.freeze({
  bytes: 2 * 1024 * 1024,
  targets: 256,
  fields: 32,
  string: 8192,
});

class CdpJsonError extends Error {
  constructor(message) {
    super(`CDP discovery: ${message}`);
    this.name = "CdpJsonError";
  }
}

function validateResource(resource) {
  if (resource !== "/json/list" && resource !== "/json/version") {
    throw new CdpJsonError("unsupported resource");
  }
}

function validateRecord(value, requiredFields) {
  if (!value || typeof value !== "object" || Array.isArray(value)) {
    throw new CdpJsonError("expected an object");
  }
  const fields = Object.keys(value);
  if (fields.length > CDP_JSON_LIMITS.fields) {
    throw new CdpJsonError("too many object fields");
  }
  for (const field of fields) {
    const limit = field === "id" ? 200
      : field === "webSocketDebuggerUrl" ? 2048 : CDP_JSON_LIMITS.string;
    if (!/^[A-Za-z][A-Za-z0-9-]{0,63}$/.test(field)
      || typeof value[field] !== "string" || value[field].length > limit) {
      throw new CdpJsonError("invalid or oversized field");
    }
  }
  for (const field of requiredFields) {
    if (!Object.hasOwn(value, field) || value[field].length === 0) {
      throw new CdpJsonError("missing required field");
    }
  }
}

function validatePayload(value, resource) {
  if (resource === "/json/list") {
    if (!Array.isArray(value) || value.length > CDP_JSON_LIMITS.targets) {
      throw new CdpJsonError("invalid or oversized target list");
    }
    for (const target of value) {
      validateRecord(target, ["id", "type"]);
      if (!Object.hasOwn(target, "url")) {
        throw new CdpJsonError("missing target URL");
      }
    }
  } else {
    validateRecord(value, ["Browser", "Protocol-Version", "webSocketDebuggerUrl"]);
    if (!/^\d{1,4}\.\d{1,4}$/.test(value["Protocol-Version"])) {
      throw new CdpJsonError("invalid protocol version");
    }
  }
  return value;
}

export async function readCdpJson(response, resource) {
  validateResource(resource);
  let reader;
  let complete = false;
  try {
    if (!response.ok || response.redirected) {
      throw new CdpJsonError("HTTP response rejected");
    }
    const declared = response.headers.get("content-length");
    if (declared !== null && (!/^(0|[1-9]\d*)$/.test(declared)
      || !Number.isSafeInteger(Number(declared)) || Number(declared) > CDP_JSON_LIMITS.bytes)) {
      throw new CdpJsonError("invalid or oversized Content-Length");
    }
    if (!response.body) throw new CdpJsonError("missing response body");
    reader = response.body.getReader();
    let buffer = new Uint8Array(Math.min(Number(declared) || 16384, 16384));
    let bytes = 0;
    for (;;) {
      const chunk = await reader.read();
      if (chunk.done) break;
      if (chunk.value.byteLength > CDP_JSON_LIMITS.bytes - bytes) {
        throw new CdpJsonError("response exceeds byte limit");
      }
      if (bytes + chunk.value.byteLength > buffer.length) {
        const expanded = new Uint8Array(Math.min(CDP_JSON_LIMITS.bytes,
          Math.max(buffer.length * 2, bytes + chunk.value.byteLength)));
        expanded.set(buffer.subarray(0, bytes));
        buffer = expanded;
      }
      buffer.set(chunk.value, bytes);
      bytes += chunk.value.byteLength;
    }
    const text = new TextDecoder("utf-8", { fatal: true }).decode(buffer.subarray(0, bytes));
    let value;
    try {
      value = JSON.parse(text);
    } catch {
      throw new CdpJsonError("invalid JSON");
    }
    const result = validatePayload(value, resource);
    complete = true;
    return result;
  } catch (error) {
    if (error instanceof CdpJsonError) throw error;
    throw new CdpJsonError("invalid UTF-8 or interrupted response");
  } finally {
    if (!complete) {
      const cancellation = reader ? reader.cancel() : response.body?.cancel();
      cancellation?.catch(() => {});
    }
    reader?.releaseLock();
  }
}

export async function fetchCdpJson(port, resource) {
  validateResource(resource);
  if (!Number.isInteger(port) || port < 1024 || port > 65535) {
    throw new CdpJsonError("invalid port");
  }
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), 2000);
  try {
    const response = await fetch(`http://127.0.0.1:${port}${resource}`, {
      redirect: "error",
      signal: controller.signal,
    });
    return await readCdpJson(response, resource);
  } catch (error) {
    controller.abort();
    if (error instanceof CdpJsonError) throw error;
    throw new CdpJsonError("request failed or timed out");
  } finally {
    clearTimeout(timeout);
  }
}
