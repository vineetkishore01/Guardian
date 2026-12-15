import { useEffect, useState } from 'react';
import { api, call } from '../api/client';
import type { Meta } from '../types/dashboard';

/** `GET /meta` once per page load: version, capabilities and whether controls need pairing. */
export function useServerMeta(): Meta | null {
  const [meta, setMeta] = useState<Meta | null>(null);
  useEffect(() => {
    call(() => api.GET('/api/v1/meta'))
      .then(setMeta)
      .catch(() => setMeta(null));
  }, []);
  return meta;
}
