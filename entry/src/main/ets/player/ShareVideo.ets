import { common } from '@kit.AbilityKit';
import { uniformTypeDescriptor } from '@kit.ArkData';
import { pasteboard } from '@kit.BasicServicesKit';
import { systemShare } from '@kit.ShareKit';

export async function shareLink(context: common.UIAbilityContext, title: string, url: string): Promise<void> {
  await share(context, new systemShare.SharedData({
    utd: uniformTypeDescriptor.UniformDataType.HYPERLINK, title: title, content: url
  }));
}

export async function shareFrame(context: common.UIAbilityContext, uri: string): Promise<void> {
  await share(context, new systemShare.SharedData({ utd: uniformTypeDescriptor.UniformDataType.PNG, uri: uri }));
}

async function share(context: common.UIAbilityContext, data: systemShare.SharedData): Promise<void> {
  try {
    const controller = new systemShare.ShareController(data);
    await controller.show(context, { selectionMode: systemShare.SelectionMode.SINGLE,
      previewMode: systemShare.SharePreviewMode.DETAIL });
  } catch (error) {
    console.error('ShareVideo failed');
    throw error as Error;
  }
}

export async function copyLink(url: string): Promise<void> {
  try {
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, url);
    await pasteboard.getSystemPasteboard().setData(data);
  } catch (error) {
    console.error('ShareVideo.copyLink failed');
    throw error as Error;
  }
}
