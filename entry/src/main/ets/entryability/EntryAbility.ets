import UIAbility from '@ohos.app.ability.UIAbility';
import window from '@ohos.window';
import hilog from '@ohos.hilog';
import http from '@ohos.net.http';
import { BusinessError } from '@ohos.base';
import { APPEARANCE_STORAGE, Appearance, applyAppearance, loadAppearance } from '../theme/Appearance';
import { configureBrewHost } from '../data/BrewHost';
import brewoBridge from 'libbrewo_bridge.so';

const TAG = 'Brewo';
const HOST = '/storage/Users/currentUser/.harmonybrew/bin/brewo-host';
const HOST_HOME = '/storage/Users/currentUser';
const HOST_PATH = '/storage/Users/currentUser/.harmonybrew/bin:/usr/bin:/bin:/vendor/bin';
const HOST_LOG = '/data/storage/el2/base/cache/brewo-host.log';
const HOST_PID = '/data/storage/el2/base/cache/brewo-host.pid';

export default class EntryAbility extends UIAbility {
  private appearance: Appearance = Appearance.System;

  private startHost(): void {
    const env: Record<string, string> = {
      'HOME': HOST_HOME,
      'USER': 'currentUser',
      'PATH': HOST_PATH,
      'TMPDIR': '/data/storage/el2/base/cache',
      'XDG_CONFIG_HOME': '/data/storage/el2/base/cache',
      'BREWO_HAP_FILES_DIR': this.context.filesDir
    };
    const envJson: string = JSON.stringify(env) as string;
    try {
      // Pair first: sends the host token into this HAP's private files dir.
      brewoBridge.spawn(HOST, '["--pair"]', HOST_LOG, '', envJson);
      // Then start the loopback host bridge; pidfile prevents duplicates.
      brewoBridge.spawn(HOST, '[]', HOST_LOG, HOST_PID, envJson);
    } catch (error) {
      hilog.error(0x0000, TAG, 'Could not start Brewo host bridge');
    }
  }

  // A host bridge started from the terminal runs as the terminal user and can
  // reach hdc; the one spawned below runs as the app uid and cannot. Reuse an
  // already running bridge so its pairing token is not overwritten by --pair.
  private async hostAlive(): Promise<boolean> {
    return new Promise<boolean>((resolve: (value: boolean) => void) => {
      const client = http.createHttp();
      client.request('http://127.0.0.1:19877/ready', {
        method: http.RequestMethod.GET,
        connectTimeout: 600,
        readTimeout: 600,
        usingProxy: false
      }).then((response: http.HttpResponse) => {
        client.destroy();
        resolve(response.responseCode > 0); // 401 still means the bridge is up
      }).catch(() => {
        client.destroy();
        resolve(false);
      });
    });
  }

  private async ensureHost(): Promise<void> {
    if (await this.hostAlive()) {
      hilog.info(0x0000, TAG, 'Reusing the running Brewo host bridge');
      return;
    }
    this.startHost();
  }

  onCreate(): void {
    configureBrewHost(this.context.filesDir);
    void this.ensureHost();
    try {
      this.appearance = loadAppearance(this.context);
    } catch (error) {
      hilog.warn(0x0000, TAG, 'Could not read saved appearance');
    }
    AppStorage.setOrCreate(APPEARANCE_STORAGE, this.appearance);
    hilog.info(0x0000, TAG, 'Brewo onCreate');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    hilog.info(0x0000, TAG, 'onWindowStageCreate');
    windowStage.loadContent('pages/Index', (err: BusinessError) => {
      if (err.code) {
        hilog.error(0x0000, TAG, 'loadContent failed: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(0x0000, TAG, 'loadContent ok');
      try {
        applyAppearance(this.context, this.appearance);
      } catch (error) {
        AppStorage.setOrCreate(APPEARANCE_STORAGE, Appearance.System);
        hilog.warn(0x0000, TAG, 'Could not apply saved appearance');
      }

      // 横屏 PC 窗口：设置合理初始尺寸
      try {
        windowStage.getMainWindow((e: BusinessError, win: window.Window) => {
          if (!e.code) {
            win.setWindowLayoutFullScreen(false).catch(() => {});
          }
        });
      } catch (e) { /* ignore */ }
    });
  }

  onDestroy(): void {
    hilog.info(0x0000, TAG, 'onDestroy');
  }
}
