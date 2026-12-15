import React, { useState } from 'react';
import { KeyRound } from 'lucide-react';
import { Input } from './Input';
import { Button } from './Button';
import { cn } from '../../lib/utils';
import { SecretWrite } from '../../types/dashboard';

/*
 * Write-only credential field.
 *
 * The server never returns a stored secret, only whether one is set. So the
 * field shows "Saved ••••" with Replace / Clear instead of a value, and the
 * form sends something only when the user typed a new value (a string) or
 * asked to remove it (null). Leaving it alone sends nothing, which the server
 * treats as "keep".
 */

export type SecretMode = 'saved' | 'editing' | 'cleared';

export interface SecretState {
  mode: SecretMode;
  value: string;
}

export function initialSecretState(isSet: boolean): SecretState {
  return { mode: isSet ? 'saved' : 'editing', value: '' };
}

/** The value to send for this field, or undefined to leave it untouched. */
export function secretWriteValue(state: SecretState): SecretWrite | undefined {
  if (state.mode === 'cleared') return null;
  if (state.mode === 'editing' && state.value.trim() !== '') return state.value.trim();
  return undefined;
}

/** True when the field will hold a value after saving. */
export function secretWillBeSet(state: SecretState, isSet: boolean): boolean {
  if (state.mode === 'cleared') return false;
  if (state.mode === 'editing' && state.value.trim() !== '') return true;
  return isSet;
}

interface SecretInputProps extends Omit<React.InputHTMLAttributes<HTMLInputElement>, 'value' | 'onChange'> {
  /** Whether the server reports a stored value. */
  isSet: boolean;
  state: SecretState;
  onStateChange: (state: SecretState) => void;
}

export function SecretInput({ isSet, state, onStateChange, className, type = 'password', ...inputProps }: SecretInputProps) {
  const [focusOnEdit, setFocusOnEdit] = useState(false);

  if (isSet && state.mode !== 'editing') {
    const cleared = state.mode === 'cleared';
    return (
      <div
        className={cn(
          'flex h-9 w-full items-center gap-2 rounded-md border border-input bg-muted/40 pl-3 pr-1 text-xs',
          cleared && 'border-dashed'
        )}
      >
        <KeyRound className="h-3.5 w-3.5 shrink-0 text-muted-foreground" aria-hidden="true" />
        <span className={cn('min-w-0 flex-1 truncate', cleared ? 'text-muted-foreground line-through' : 'text-foreground')}>
          {cleared ? 'Will be removed on save' : 'Saved ••••'}
        </span>
        {cleared ? (
          <Button variant="ghost" size="xs" onClick={() => onStateChange({ mode: 'saved', value: '' })}>
            Undo
          </Button>
        ) : (
          <>
            <Button
              variant="outline"
              size="xs"
              onClick={() => {
                setFocusOnEdit(true);
                onStateChange({ mode: 'editing', value: '' });
              }}
            >
              Replace
            </Button>
            <Button
              variant="ghost"
              size="xs"
              className="hover:text-crit"
              onClick={() => onStateChange({ mode: 'cleared', value: '' })}
            >
              Clear
            </Button>
          </>
        )}
      </div>
    );
  }

  return (
    <div className="flex items-center gap-1.5">
      <Input
        {...inputProps}
        type={type}
        autoComplete="off"
        autoFocus={focusOnEdit}
        value={state.value}
        onChange={(e) => onStateChange({ mode: 'editing', value: e.target.value })}
        className={cn('flex-1', className)}
      />
      {isSet && (
        <Button variant="ghost" size="xs" onClick={() => onStateChange({ mode: 'saved', value: '' })}>
          Keep saved
        </Button>
      )}
    </div>
  );
}
