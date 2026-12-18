export const decode: (data: ArrayBuffer) => string;
export const manifest: (data: ArrayBuffer) => string;
export const clock: (positionMs: number, playing: boolean, rate: number) => number;
export const supportsVideo: (codec: number, width: number, height: number) => boolean;
