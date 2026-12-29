export const decode: (data: ArrayBuffer) => string;
export const manifest: (data: ArrayBuffer) => string;
export const clock: (positionMs: number, playing: boolean, rate: number) => number;
export const supportsVideo: (codec: number, width: number, height: number) => boolean;
export const closeManifest: (port: number) => number;
export const startAnime: (surface: string, event: (value: string) => void) => number;
export const setAnime: (handle: number, width: number, height: number, mode: number, ratio: number) => void;
export const manifestStats: (port: number) => string;
export const setWindow: (port: number, position: number, target: number, flags: number, duration: number) => void;
