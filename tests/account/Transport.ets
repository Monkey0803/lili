// Isolated simulator fixture, never imported by the production entry module.
import { util } from '@kit.ArkTS';
import { authenticatedForm } from './Form';
interface Reply { header?: Object; result: string; cookies: string }
let cookieInUse: string = '';
// Inline image keeps shared-element tests independent of network permissions.
const cover: string = 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';
const poster: string = '{"season_id":77,"title":"模拟追番","cover":"' + cover + '","type":1,"user_status":{"login":1,"follow":1},"episodes":[{"id":71,"aid":700,"cid":600,"bvid":"BVTEST","title":"1","duration":100000}]}';
const expireOnRestart: boolean = false;
let rotated: boolean = false;
let sequence: number = 0;
let calls: number = 0;
interface Bucket { id: number; title: string; attr: number }
interface Tag { tagid: number; name: string }
class Shelf {
  buckets: Bucket[] = [{ id: 11, title: '默认收藏夹', attr: 0 }, { id: 22, title: '稍后学习', attr: 3 }];
  tags: Tag[] = [{ tagid: 0, name: '默认分组' }, { tagid: 7, name: '技术' }];
  selected: string[] = [];
  history: boolean = true;
  watched: boolean = true;
  queued: boolean = true;
  saved: number[] = [11];
}
const shelves: Map<string, Shelf> = new Map<string, Shelf>();
function shelfFor(cookie: string): Shelf {
  if (!shelves.has(cookie)) { shelves.set(cookie, new Shelf()); }
  return shelves.get(cookie)!;
}
export const AGENT: string = '';
export const REFERER: string = '';
export let sessionVersion: number = 0;
export function useSession(cookie: string, onRejected?: () => void): void {
  if (cookieInUse !== cookie) { sessionVersion++; }
  cookieInUse = cookie;
}

export async function requestApi(path: string, binary: boolean = false, cookie: string = cookieInUse): Promise<Reply> {
  if (path.startsWith('v2/search/trending/ranking?') || path.startsWith('web-interface/suggest?')) {
    const hot = path.startsWith('v2/');
    const words: string[] = [];
    for (let i = 1; i <= 30; i++) {
      words.push('{"keyword":"' + (hot ? '模拟热搜' : '模拟联想') + i + '"}');
    }
    const items = '[' + words.join(',') + ']';
    return response(hot ? '{"list":' + items + '}' : '{"result":{"tag":' + items + '}}');
  }
  const uid = cookie.includes('SESSDATA=fixture-a') ? 10001 : (cookie.includes('SESSDATA=fixture-b') ? 10002 : 0);
  if (path === 'web-interface/nav') {
    if (expireOnRestart && !rotated && cookie.includes('fixture-a-new')) {
      return { cookies: '', result: '{"code":-101}' };
    }
    return { cookies: '', result: '{"code":0,"data":{"isLogin":' + (uid > 0) + ',"mid":' + uid +
      ',"uname":"模拟账号 ' + (uid === 10001 ? 'A' : 'B') + '","face":"","wbi_img":{"img_url":"https://example.invalid/0123456789abcdef0123456789abcdef.png","sub_url":"https://example.invalid/0123456789abcdef0123456789abcdef.png"},"level_info":{"current_level":5},"money":26.5,"vipStatus":1}}' };
  }
  if (path.startsWith('web-interface/card?mid=88&')) {
    return response('{"card":{"mid":"88","name":"模拟 UP 主","face":"","sign":"分享编程与生活"},"archive_count":1,"follower":320,"following":' + followed + '}');
  }
  if (path.startsWith('space/wbi/arc/search?') && path.includes('mid=88&') && path.includes('w_rid=')) {
    return response('{"list":{"vlist":[{"mid":88,"bvid":"BVTEST","pic":"' + cover + '","length":"01:40","title":"模拟 UP 主的视频投稿"}]},"page":{"count":1}}');
  }
  if (path.startsWith('polymer/web-dynamic/v1/feed/')) {
    if (path.includes('feed/all') && !uid) { return { cookies: '', result: '{"code":-101}' }; }
    if (path.includes('offset=9007199254740995')) {
      return response('{"items":[' + event(2) + ',' + event(3) + '],"has_more":false}');
    }
    return response('{"items":[' + event(1) + ',' + event(2) + '],"has_more":true,"offset":"9007199254740995"}');
  }
  if (path.startsWith('polymer/web-dynamic/v1/detail?id=')) {
    const n = Number(path.split('id=')[1].split('&')[0].slice(-1));
    return response('{"item":' + event(n, true) + '}');
  }
  if (path === 'web-interface/nav/stat') { return response('{"following":1,"follower":36,"dynamic_count":5}'); }
  const shelf = shelfFor(cookie);
  const saved = shelf.saved;
  const video = fixtureVideo(saved.length > 0);
  if (path.startsWith('space/bangumi/follow/list?')) {
    return response('{"list":[' + poster + '],"total":1}');
  }
  if (path.startsWith('web-interface/history/cursor')) {
    if (!shelf.history) { return response('{"list":[]}'); }
    return response('{"list":[{"title":"模拟观看记录 ' + uid + '","history":{"bvid":"BVTEST","oid":700,"cid":600},' +
      '"cover":"' + cover + '","view_at":1797511672,"progress":32}]}');
  }
  if (path === 'v2/history/toview') {
    const later: string[] = [];
    if (shelf.queued) { later.push(video); }
    if (shelf.watched) { later.push('{"bvid":"BVSEEN","aid":701,"title":"已看视频","progress":-1}'); }
    return response('{"list":[' + later.join(',') + ']}');
  }
  const person = '{"mid":88,"uname":"模拟 UP 主","face":"","sign":"分享编程与生活"}';
  if (path.startsWith('relation/followings?')) { return response('{"total":1,"list":[' + person + ']}'); }
  if (path === 'relation/tags') { return response(JSON.stringify(shelf.tags)); }
  if (path.startsWith('relation/tag/user?')) {
    const groups: Record<string, string> = {};
    shelf.selected.forEach((id: string) => { groups[id] = '模拟分组'; });
    return response(JSON.stringify(groups));
  }
  if (path.startsWith('relation/tag?')) {
    const id = path.split('tagid=')[1].split('&')[0];
    return response(shelf.selected.includes(id) || (!shelf.selected.length && id === '0') ? '[' + person + ']' : '[]');
  }
  if (path.startsWith('v3/fav/resource/list?')) {
    const folder = Number(path.split('media_id=')[1].split('&')[0]);
    return response('{"medias":[' + (saved.includes(folder) ? video : '') + '],"has_more":false}');
  }
  if (path.startsWith('v3/fav/folder/info?')) {
    return response(JSON.stringify(shelf.buckets.find((f: Bucket) => f.id === Number(path.split('=')[1]))));
  }
  if (path.startsWith('web-interface/view?')) { return response(video); }
  if (path.startsWith('web-interface/archive/relation')) {
    return response('{"attention":' + followed + ',"favorite":' + !!saved.length + ',"coin":' + coins + ',"like":' + liked + '}');
  }
  if (path.startsWith('v3/fav/folder/created')) {
    const rows = shelf.buckets.map((f: Bucket) => JSON.stringify(f).slice(0, -1) +
      ',"fav_state":' + Number(saved.includes(f.id)) + '}');
    return response('{"list":[' + rows.join(',') + ']}');
  }
  if (path.startsWith('v2/reply/main')) {
    return response('{"cursor":{"is_end":true,"all_count":2},"replies":[' + row(51, '模拟评论', 1) + ']}');
  }
  if (path.startsWith('v2/reply/reply')) {
    return response('{"page":{"count":1},"replies":[' + row(52, '模拟楼中楼', 0) + ']}');
  }
  console.info('AccountFixture feed as ' + uid);
  if (path.startsWith('web-interface/index/')) { return response('{"item":[' + video + ']}'); }
  return { cookies: '', result: '{"code":0,"data":{"item":[],"list":[],"no_more":true}}' };
}

export async function requestQr(key: string = ''): Promise<Reply> {
  if (!key) {
    calls = 0;
    sequence++;
    return { cookies: '', result: '{"code":0,"data":{"qrcode_key":"test","url":"https://account.bilibili.com/fixture"}}' };
  }
  calls++;
  if (calls === 1) { return { cookies: '', result: '{"code":0,"data":{"code":86090}}' }; }
  if (sequence === 1) {
    return { cookies: 'SESSDATA=fixture-a; Path=/; HttpOnly\r\nbili_jct=test; DedeUserID=10001',
      result: '{"code":0,"data":{"code":0,"refresh_token":"old"}}' };
  }
  if (sequence === 2) {
    return { cookies: '', result: '{"code":0,"data":{"code":0,"url":"https://example.invalid/?SESSDATA=fixture-b&bili_jct=test&DedeUserID=10002"}}' };
  }
  return { cookies: '', result: '{"code":0,"data":{"code":86038}}' };
}

function fixtureVideo(saved: boolean): string {
  return '{"bvid":"BVTEST","aid":700,"cid":600,"title":"互动测试 · 离线模拟视频","pic":"' + cover +
    '","duration":100,"owner":{"mid":88,"name":"模拟 UP 主","face":""},"stat":{"like":' + (12 + Number(liked)) +
    ',"coin":' + (5 + coins) + ',"favorite":' + (saved ? 4 : 3) + ',"reply":2,"view":100}}';
}
let followed: boolean = false;
let liked: boolean = false;
let coins: number = 0;

let serial: number = 60;
let failFirstSheetComment: boolean = true;
function response(data: string): Reply { return { cookies: '', result: '{"code":0,"data":' + data + '}' }; }

interface RankingReply { responseCode: number; result: ArrayBuffer }
export async function requestRanking(rid: number): Promise<RankingReply> {
  const body = response('{"list":[' + fixtureVideo(shelfFor(cookieInUse).saved.length > 0) + '],"rid":' + rid + '}');
  const bytes = new util.TextEncoder().encodeInto(body.result);
  return { responseCode: 200, result: bytes.buffer as ArrayBuffer };
}

function row(id: number, message: string, children: number): string {
  return '{"rpid":' + id + ',"member":{"uname":"模拟用户","avatar":""},"content":{"message":' +
    JSON.stringify(message) + '},"like":2,"action":0,"rcount":' + children + ',"ctime":1797511672}';
}

export async function postApi(path: string, fields: Record<string, string>): Promise<Reply> {
  const body = authenticatedForm(cookieInUse, fields);
  if (!body.endsWith('&csrf=test')) { throw new Error('缺少测试校验值'); }
  let info = '';
  let data = 'null';
  const shelf = shelfFor(cookieInUse);
  const saved = shelf.saved;
  info = path;
  if (path === 'v2/history/delete' && fields['kid'] === 'archive_700' || path === 'v2/history/clear') {
    shelf.history = false;
  } else if (path === 'v2/history/toview/add' && fields['aid'] === '700') {
    shelf.queued = true;
  } else if (path === 'v2/history/toview/v2/dels') {
    if (fields['resources'] === '700') { shelf.queued = false; }
    else { shelf.watched = false; }
  } else if (path === 'v2/history/toview/del' && fields['viewed'] === 'true') {
    shelf.watched = false;
  } else if (path === 'v2/history/toview/clear') {
    shelf.watched = false;
    shelf.queued = false;
  } else if (path === 'v3/fav/folder/add') {
    shelf.buckets.push({ id: ++serial, title: fields['title'], attr: 2 + Number(fields['privacy']) });
  } else if (path === 'v3/fav/folder/edit') {
    shelf.buckets.forEach((f: Bucket) => { if (f.id === Number(fields['media_id'])) { f.title = fields['title']; } });
  } else if (path === 'v3/fav/folder/del') {
    shelf.buckets = shelf.buckets.filter((f: Bucket) => f.id !== Number(fields['media_ids']));
  } else if (path === 'relation/tag/create') {
    shelf.tags.push({ tagid: ++serial, name: fields['tag'] });
  } else if (path === 'relation/tag/update') {
    shelf.tags.forEach((t: Tag) => { if (t.tagid === Number(fields['tagid'])) { t.name = fields['name']; } });
  } else if (path === 'relation/tag/del') {
    shelf.tags = shelf.tags.filter((t: Tag) => t.tagid !== Number(fields['tagid']));
    shelf.selected = shelf.selected.filter((id: string) => id !== fields['tagid']);
  } else if (path === 'relation/tags/addUsers' && fields['fids'] === '88') {
    shelf.selected = fields['tagids'] === '0' ? [] : fields['tagids'].split(',');
    info += ' tags=' + fields['tagids'];
  } else if (path === 'relation/modify' && fields['fid'] === '88') {
    followed = fields['act'] === '1';
    info = 'follow=' + followed;
  } else if (path === 'web-interface/archive/like' && fields['aid'] === '700') {
    liked = fields['like'] === '1';
    info = 'like=' + liked;
  } else if (path === 'web-interface/coin/add' && fields['aid'] === '700') {
    const n = Number(fields['multiply']);
    if (n + coins > 2 || n < 1) { throw new Error('数量错误'); }
    coins += n;
    info = 'coins=' + coins;
  } else if (path === 'v3/fav/resource/batch-deal' && fields['resources'] === '700:2') {
    shelf.saved = shelf.buckets.map((f: Bucket) => f.id).filter((id: number) => fields['add_media_ids'].split(',').includes(String(id)) ||
      (saved.includes(id) && !fields['del_media_ids'].split(',').includes(String(id))));
    info = 'folders=' + shelf.saved.join(',');
  } else if (path === 'v2/reply/action' && fields['oid'] === '700') {
    info = 'vote=' + fields['action'] + ' rpid=' + fields['rpid'];
  } else if (path === 'v2/reply/add' && fields['oid'] === '700' && fields['message']) {
    // The offline sheet regression can exercise dismissal while busy and retry the same draft.
    if (fields['message'] === 'SheetQA' && failFirstSheetComment) {
      failFirstSheetComment = false;
      await new Promise<void>((resolve: () => void) => { setTimeout(resolve, 4500); });
      throw new Error('模拟发送失败，请重试');
    }
    info = 'comment root=' + (fields['root'] || '0') + ' parent=' + (fields['parent'] || '0');
    info += ' images=' + (fields['pictures'] ? (JSON.parse(fields['pictures']) as Object[]).length : 0);
    data = '{"reply":' + row(++serial, fields['message'], 0) + '}';
  } else { throw new Error('未匹配模拟参数'); }
  console.info('SocialFixture ' + info);
  return response(data);
}

function event(n: number, full: boolean = false): string {
  let content = '{"desc":{"text":"今天更新了新视频，欢迎来看看。"},"major":{"archive":{"bvid":"BVTEST","title":"模拟 UP 主的视频投稿","duration_text":"01:40","cover":"' + cover + '"}}}';
  if (n === 1) {
    const text = full ? '从拍摄到剪辑，记录这一周的创作过程。周末会分享完整教程，欢迎在评论里留下你感兴趣的话题。' : '从拍摄到剪辑，记录这一周的创作过程。';
    content = '{"major":{"opus":{"title":"本周创作手记","summary":{"text":"' + text + '"}}}}';
  }
  if (n === 3) { content = '{"desc":{"text":"转发一条动态"}}'; }
  return '{"id_str":"115000000000000000' + n + '","modules":{"module_author":{"mid":88,"name":"模拟 UP 主","face":"","pub_time":"今天 10:30"},' +
    '"module_dynamic":' + content + ',"module_stat":{"like":{"count":32},"comment":{"count":8},"forward":{"count":2}}}' +
    (n === 3 ? ',"orig":' + event(1) : '') + '}';
}

const actor: string = '{"mid":88,"nickname":"模拟 UP 主","avatar":""}';
const praise: string = '{"id":901,"counts":3,"users":[' + actor +
  '],"like_time":1797511672,"item":{"business":"评论","title":"这个分镜太棒了！"}}';
const reply: string = '{"id":9007199254740995,"user":' + actor +
  ',"reply_time":1797511672,"item":{"source_content":"谢谢支持！明天会发第二集。","target_reply_content":"期待下一集！","uri":"https://www.bilibili.com/video/BV1ZnCyzUEUg"}}';
const sent: string[] = [];
function chatLine(id: string, sender: number, text: string): string {
  return '{"msg_key":' + id + ',"msg_seqno":' + id + ',"msg_type":1,"sender_uid":' + sender +
    ',"timestamp":1797511672,"content":' + JSON.stringify(JSON.stringify({ content: text })) + '}';
}
export async function messageRequest(path: string, fields?: Record<string, string>): Promise<string> {
  if (!cookieInUse) { throw new Error('缺少会话'); }
  const first = cookieInUse.includes('fixture-a');
  const recent = chatLine('9007199254740995', 88, '上次说的教程已经更新了。');
  let data = '{}';
  if (path.startsWith('msgfeed/unread?')) {
    data = first ? '{"reply":2,"at":1,"like":3,"sys_msg":1}' : '{}';
  } else if (path.includes('/single_unread?')) {
    data = first ? '{"follow_unread":1}' : '{}';
  } else if (!first) {
    data = '{"items":[]}';
  } else if (path.startsWith('msgfeed/reply?')) {
    if (path.includes('&id=')) {
      if (!path.includes('&id=9007199254740995&reply_time=1797511672')) { throw new Error('游标错误'); }
      data = '{"items":[' + reply + ',{"id":902,"user":' + actor +
        ',"item":{"source_content":"这条是更早的回复。"}}],"cursor":{"is_end":true}}';
    } else {
      data = '{"items":[' + reply + '],"cursor":{"id":9007199254740995,"time":1797511672,"is_end":false}}';
    }
  } else if (path.startsWith('msgfeed/at?')) {
    data = '{"items":[{"id":303,"user":' + actor + ',"at_time":1797511672,"item":{"source_content":"@模拟账号 A 一起来看本周手记吧","uri":"https://t.bilibili.com/1150000000000000001"}}]}';
  } else if (path.startsWith('msgfeed/like?')) {
    data = '{"latest":{"items":[' + praise + ']},"total":{"items":[' + praise + ']}}';
  } else if (path.startsWith('sys-msg/')) {
    data = '[{"id":403,"title":"创作周报已生成","content":' + JSON.stringify('{"web":"你关注的创作者本周更新了 5 条视频。"}') +
      ',"time_at":"12/17 10:30"}]';
  } else if (path.includes('/get_sessions?') && path.includes('w_rid=')) {
    data = '{"session_list":[{"talker_id":88,"session_type":1,"session_ts":1797511672000000,"unread_count":1,"last_msg":' +
      (sent[0] || recent) + '}]}';
  } else if (path.includes('/user/cards?')) {
    data = '{"88":{"name":"模拟 UP 主","face":""}}';
  } else if (path.includes('/fetch_session_msgs?') && path.includes('talker_id=88')) {
    if (path.includes('end_seqno=9007199254740995')) {
      data = '{"messages":[' + chatLine('9007199254740993', 10001, '请问什么时候更新教程？') + ']}';
    } else {
      data = '{"messages":[' + sent.concat([recent]).join(',') + '],"has_more":1}';
    }
  } else if (path.startsWith('web_im/v1/web_im/send_msg?') && fields && path.includes('w_rid=') &&
    fields['msg[sender_uid]'] === '10001' && fields['msg[receiver_id]'] === '88' &&
    authenticatedForm(cookieInUse, fields, true).endsWith('&csrf=test&csrf_token=test')) {
    const id = '9100000000000000' + String(sent.length + 1);
    const message = JSON.parse(fields['msg[content]']) as Record<string, string>;
    sent.unshift(chatLine(id, 10001, message['content']));
    console.info('InboxFixture local send acknowledged');
    data = '{"msg_key":' + id + '}';
  } else { throw new Error('未匹配的消息请求'); }
  return response(data).result;
}

export async function uploadComment(bytes: ArrayBuffer): Promise<Reply> {
  const header = new Uint8Array(bytes);
  if (!cookieInUse || header[0] !== 255 || header[1] !== 216) { throw new Error('模拟图片校验失败'); }
  console.info('SocialFixture JPEG bytes=' + bytes.byteLength);
  return response('{"image_url":"https://i0.hdslb.com/bfs/new_dyn/test.jpg","image_width":360,"image_height":780}');
}

export async function coverBytes(url: string): Promise<ArrayBuffer> { throw new Error('离线无封面'); }
export async function subtitleText(url: string): Promise<string> { throw new Error('离线无字幕'); }
export async function pgc<T>(path: string, fields?: Record<string, string>): Promise<T> {
  if (path === 'view/web/season?season_id=77') { return JSON.parse(poster) as T; }
  throw new Error('离线无剧集');
}

export async function passportRequest(path: string, cookie: string, fields?: Record<string, string>): Promise<Reply> {
  if (path === 'cookie/info') { return response('{"refresh":true,"timestamp":1700000000000}'); }
  if (/^correspond\/1\/[a-f0-9]{256}$/.test(path)) { return { result: '<div id="1-name">fixture</div>', cookies: '' }; }
  if (path === 'cookie/refresh' && fields?.['refresh_csrf'] === 'fixture') {
    rotated = true;
    return { result: '{"code":0,"data":{"refresh_token":"new"}}', cookies: cookie.replace('fixture-a;', 'fixture-a-new;') };
  }
  if (path === 'confirm/refresh' && fields?.['refresh_token'] === 'old' && cookie.includes('fixture-a-new')) {
    return response('{}');
  }
  throw new Error('invalid fixture request');
}

export async function requestSegments(bvid: string, cid: number, categories: string[]): Promise<string> {
  return "[]";
}

// The offline bundle has no network access or writable segment service.
export async function shortTarget(_url: string): Promise<string> { throw new Error('离线测试不解析短链接'); }
export async function writeSegment(_vote: boolean, _body: string): Promise<number> { return 503; }
export async function heatData(_aid: number, _cid: number, _bvid: string): Promise<string> { return '[]'; }
export async function storyboardIndex(_url: string): Promise<ArrayBuffer> { return new ArrayBuffer(0); }
