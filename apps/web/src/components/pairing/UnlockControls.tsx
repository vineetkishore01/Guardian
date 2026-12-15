import React, { useCallback, useEffect, useRef, useState } from 'react';
import { KeyRound, Loader2, Terminal } from 'lucide-react';
import { Dialog } from '../ui/Dialog';
import { Button } from '../ui/Button';
import { Input, Field } from '../ui/Input';
import { api, call, errorMessage, setUnlockHandler } from '../../api/client';

/*
 * "Unlock controls": the only prompt Guardian ever shows. Viewing never asks
 * for anything. The first control action from an unpaired browser lands here;
 * entering the six-digit code from `docker logs guardian` sets an httpOnly
 * device cookie, and the action is retried.
 */

function defaultDeviceName(): string {
  const ua = navigator.userAgent;
  const browser = /Firefox\//.test(ua) ? 'Firefox' : /Edg\//.test(ua) ? 'Edge' : /Chrome\//.test(ua) ? 'Chrome' : /Safari\//.test(ua) ? 'Safari' : 'Browser';
  const os = /Mac OS X/.test(ua) ? 'Mac' : /Windows/.test(ua) ? 'Windows' : /Android/.test(ua) ? 'Android' : /iPhone|iPad/.test(ua) ? 'iOS' : /Linux/.test(ua) ? 'Linux' : '';
  return os ? `${browser} on ${os}` : browser;
}

export function UnlockControlsProvider({ children }: { children: React.ReactNode }) {
  const [open, setOpen] = useState(false);
  const [code, setCode] = useState('');
  const [name, setName] = useState(defaultDeviceName);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);
  /** Resolvers of every request waiting on this prompt; all retry once paired. */
  const waiting = useRef<Array<(paired: boolean) => void>>([]);

  const settle = useCallback((paired: boolean) => {
    const pending = waiting.current;
    waiting.current = [];
    pending.forEach((resolve) => resolve(paired));
  }, []);

  useEffect(() => {
    setUnlockHandler(
      () =>
        new Promise<boolean>((resolve) => {
          waiting.current.push(resolve);
          setError(null);
          setNotice(null);
          setCode('');
          setOpen(true);
        })
    );
    return () => setUnlockHandler(null);
  }, []);

  const close = (paired: boolean) => {
    setOpen(false);
    settle(paired);
  };

  const submit = async (e: React.FormEvent) => {
    e.preventDefault();
    setBusy(true);
    setError(null);
    try {
      // Called directly (not through `call`) so a wrong code is not mistaken
      // for "needs pairing" and does not reopen this prompt.
      const { response, error: body } = await api.POST('/api/v1/pair', {
        body: { code: code.trim(), name: name.trim() || undefined, client: 'web' },
      });
      if (!response.ok) {
        const message = (body as { error?: { message?: string } } | undefined)?.error?.message;
        throw new Error(message ?? `HTTP ${response.status}`);
      }
      close(true);
    } catch (err) {
      setError(errorMessage(err));
    } finally {
      setBusy(false);
    }
  };

  const requestNewCode = async () => {
    setError(null);
    try {
      await call(() => api.POST('/api/v1/pair/new-code'));
      setNotice('A new code was printed to the Guardian log.');
    } catch (err) {
      setError(errorMessage(err));
    }
  };

  return (
    <>
      {children}
      <Dialog
        open={open}
        onOpenChange={(next) => {
          if (!next) close(false);
        }}
        title="Unlock controls"
        description="Viewing is open to anyone on your network. Restarting, updating, settings and power need this browser to be paired once."
        maxWidth="md"
        footer={
          <div className="flex w-full items-center justify-between gap-2">
            <Button variant="ghost" size="sm" onClick={requestNewCode}>
              I need a new code
            </Button>
            <div className="flex gap-2">
              <Button variant="outline" size="sm" onClick={() => close(false)}>
                Not now
              </Button>
              <Button type="submit" form="unlock-controls" size="sm" disabled={busy || !/^\d{6}$/.test(code.trim())}>
                {busy ? <Loader2 className="h-3.5 w-3.5 animate-spin" aria-hidden="true" /> : <KeyRound className="h-3.5 w-3.5" aria-hidden="true" />}
                Pair this browser
              </Button>
            </div>
          </div>
        }
      >
        <form id="unlock-controls" onSubmit={submit} className="space-y-4">
          <div className="flex items-start gap-2 rounded-md border border-border bg-muted/40 p-3 text-xs text-muted-foreground">
            <Terminal className="mt-0.5 h-3.5 w-3.5 shrink-0" aria-hidden="true" />
            <p>
              On the server, run <code className="rounded bg-muted px-1 font-mono text-foreground">docker logs guardian</code> and
              find the line <span className="font-mono text-foreground">Guardian pairing code</span>. Codes last 10 minutes and work once.
              A paired device can also show one under Settings → Devices.
            </p>
          </div>
          <Field label="Pairing code" htmlFor="pair-code">
            <Input
              id="pair-code"
              inputMode="numeric"
              autoComplete="one-time-code"
              autoFocus
              maxLength={6}
              placeholder="000000"
              value={code}
              onChange={(e) => setCode(e.target.value.replace(/\D/g, '').slice(0, 6))}
              className="font-mono text-lg tracking-[0.4em]"
            />
          </Field>
          <Field label="Device name" hint="Shown in Settings → Devices, where you can revoke it." htmlFor="pair-name">
            <Input id="pair-name" value={name} maxLength={80} onChange={(e) => setName(e.target.value)} />
          </Field>
          {error && <p className="text-xs text-crit" role="alert">{error}</p>}
          {notice && !error && <p className="text-xs text-muted-foreground" role="status">{notice}</p>}
        </form>
      </Dialog>
    </>
  );
}
