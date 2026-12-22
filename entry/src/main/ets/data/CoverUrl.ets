export function coverUrl(pic: string): string {
  return pic.startsWith('//') ? 'https:' + pic : pic.replace('http:', 'https:');
}
