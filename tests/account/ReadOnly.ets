// Test-only entry point. Never print account identifiers, response bodies or session data.
import { library, PROFILE, HISTORY, LATER, FOLLOWING, FAVORITES } from '../personal/Library';
import { listGroups } from '../personal/Management';
import { badges } from '../messages/Service';
import { posters } from '../series/Series';
import { detail, stream } from '../data/Bili';
import { relation, following, comments } from '../social/Api';
import { Captions } from '../player/Captions';

async function check(name: string, task: () => Promise<boolean>): Promise<void> {
  try {
    const populated = await task();
    console.info('Lili QA ' + name + (populated ? ' OK' : ' EMPTY'));
  } catch (_) { console.warn('Lili QA ' + name + ' ERROR'); }
}

export async function checkAccount(uid: string): Promise<void> {
  if (!uid) { return; }
  for (const section of [PROFILE, HISTORY, LATER, FAVORITES, FOLLOWING]) {
    await check(section, async () => {
      const page = await library(uid, section, '', '');
      if (section === FAVORITES && page.rows.length) {
        await check('folder', async () => (await library(uid, section, page.rows[0].id, '')).rows.length > 0);
      }
      return page.rows.length > 0;
    });
  }
  await check('groups', async () => (await listGroups()).length > 0);
  await check('series', async () => !!(await posters(6, 0, 1, uid)).list?.length);
  await check('movies', async () => !!(await posters(7, 0, 1, uid)).list?.length);
  await check('badge-shape', async () => (await badges()).length === 5);
  await check('detail', async () => {
    const video = await detail('BV1uZmoz2EKQ');
    await check('relation', async () => !!(await relation(video.aid, video.bvid)));
    await check('following', async () => typeof (await following(video.creator)) === 'boolean');
    await check('comments', async () => !!(await comments(video.aid, 0, '', false)));
    await check('captions', async () => {
      const captions = new Captions();
      captions.reset(video.aid, video.cid, video.bvid);
      await captions.discover();
      if (captions.message.includes('失败') || captions.message.includes('登录')) { throw new Error('captions'); }
      if (!captions.tracks.length) { return false; }
      await captions.select(captions.tracks[0], false);
      if (captions.primary.error) { throw new Error('subtitle'); }
      return captions.primary.rows.length > 0;
    });
    await check('dash', async () => {
      const source = await stream(video.bvid, video.cid, true, 0);
      console.info('Lili QA qn=' + source.quality);
      return !!source.url;
    });
    return !!video.aid;
  });
  console.info('Lili QA done');
}
