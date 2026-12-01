import { serveIcon } from '../_lib/icon.js';
export const onRequestGet = ctx => serveIcon(ctx, 'app-512.png');
