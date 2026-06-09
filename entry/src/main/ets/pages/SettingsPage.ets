import { router } from '@kit.ArkUI';
import { promptAction } from '@kit.ArkUI';
import { http } from '@kit.NetworkKit';
import { StorageService } from '../service/StorageService';
import { AppConstants } from '../constants/AppConstants';

@Entry
@Component
struct SettingsPage {
  @State apiKey: string = '';
  @State baseUrl: string = '';
  @State model: string = '';
  @State globalSystemPrompt: string = '';
  @State showApiKey: boolean = false;
  @State isTesting: boolean = false;
  @State saveButtonText: string = '保存设置';

  async aboutToAppear(): Promise<void> {
    let context = getContext(this);
    await StorageService.init(context);
    this.apiKey = await StorageService.getApiKey();
    this.baseUrl = await StorageService.getBaseUrl();
    this.model = await StorageService.getModel();
    this.globalSystemPrompt = await StorageService.getGlobalSystemPrompt();
  }

  async saveSettings(): Promise<void> {
    try {
      await StorageService.setApiKey(this.apiKey);
      await StorageService.setBaseUrl(this.baseUrl);
      await StorageService.setModel(this.model);
      await StorageService.setGlobalSystemPrompt(this.globalSystemPrompt);
      this.saveButtonText = '已保存';
      promptAction.showToast({ message: '设置已保存' });
      setTimeout(() => {
        this.saveButtonText = '保存设置';
      }, 2000);
    } catch (err) {
      promptAction.showToast({ message: '保存失败' });
    }
  }

  async testConnection(): Promise<void> {
    if (!this.apiKey) {
      promptAction.showToast({ message: '请先填写 API Key' });
      return;
    }

    this.isTesting = true;
    let url = this.baseUrl;
    if (!url.endsWith('/')) {
      url += '/';
    }
    url += 'models';

    let httpReq = http.createHttp();
    try {
      let response = await httpReq.request(url, {
        method: http.RequestMethod.GET,
        header: {
          'Authorization': 'Bearer ' + this.apiKey
        },
        connectTimeout: 15000,
        readTimeout: 15000
      });

      if (response.responseCode === 200) {
        promptAction.showToast({ message: '连接成功' });
      } else if (response.responseCode === 401) {
        promptAction.showToast({ message: 'API Key 无效' });
      } else {
        promptAction.showToast({ message: '连接失败: ' + response.responseCode });
      }
    } catch (err) {
      promptAction.showToast({ message: '连接失败，请检查 Base URL' });
    } finally {
      httpReq.destroy();
      this.isTesting = false;
    }
  }

  build() {
    Column() {
      // Top Bar
      Row() {
        Button() {
          Text('←')
            .fontSize(22)
            .fontColor('#333333')
        }
        .width(36)
        .height(36)
        .backgroundColor(Color.Transparent)
        .borderColor(Color.Transparent)
        .onClick(() => {
          router.back();
        })

        Text('设置')
          .fontSize(18)
          .fontWeight(FontWeight.Medium)
          .fontColor('#1A1A1A')
          .layoutWeight(1)
          .textAlign(TextAlign.Center)

        // Placeholder for symmetry
        Row().width(36).height(36)
      }
      .width('100%')
      .height(52)
      .padding({ left: 8, right: 8 })
      .backgroundColor('#FAFAFA')

      // Scrollable content
      Scroll() {
        Column({ space: 16 }) {
          // API Key Section
          this.buildSectionHeader('API 配置')

          Column() {
            Row() {
              Text('API Key')
                .fontSize(14)
                .fontColor('#666666')
                .fontWeight(FontWeight.Medium)
            }
            .width('100%')
            .margin({ bottom: 8 })

            Row() {
              TextInput({
                text: this.apiKey,
                placeholder: 'sk-...'
              })
                .fontSize(14)
                .type(this.showApiKey ? InputType.Normal : InputType.Password)
                .layoutWeight(1)
                .backgroundColor('#F5F5F5')
                .borderRadius(8)
                .padding({ left: 12, right: 12 })
                .height(44)
                .onChange((value: string) => {
                  this.apiKey = value;
                })

              Button() {
                Text(this.showApiKey ? '隐' : '显')
                  .fontSize(12)
                  .fontColor('#666666')
              }
              .width(36)
              .height(36)
              .backgroundColor(Color.Transparent)
              .borderColor(Color.Transparent)
              .onClick(() => {
                this.showApiKey = !this.showApiKey;
              })
              .margin({ left: 4 })
            }

            Text('请输入 OpenAI 兼容的 API Key')
              .fontSize(11)
              .fontColor('#AAAAAA')
              .margin({ top: 4 })
          }
          .width('100%')
          .padding(16)
          .backgroundColor('#FFFFFF')
          .borderRadius(12)
          .shadow({ radius: 2, color: '#00000008', offsetY: 1 })

          // Base URL Section
          Column() {
            Row() {
              Text('Base URL')
                .fontSize(14)
                .fontColor('#666666')
                .fontWeight(FontWeight.Medium)
            }
            .width('100%')
            .margin({ bottom: 8 })

            TextInput({
              text: this.baseUrl,
              placeholder: AppConstants.DEFAULT_BASE_URL
            })
              .fontSize(14)
              .backgroundColor('#F5F5F5')
              .borderRadius(8)
              .padding({ left: 12, right: 12 })
              .height(44)
              .onChange((value: string) => {
                this.baseUrl = value;
              })

            Text('默认: ' + AppConstants.DEFAULT_BASE_URL)
              .fontSize(11)
              .fontColor('#AAAAAA')
              .margin({ top: 4 })
          }
          .width('100%')
          .padding(16)
          .backgroundColor('#FFFFFF')
          .borderRadius(12)
          .shadow({ radius: 2, color: '#00000008', offsetY: 1 })

          // Model Section
          Column() {
            Row() {
              Text('模型名称')
                .fontSize(14)
                .fontColor('#666666')
                .fontWeight(FontWeight.Medium)
            }
            .width('100%')
            .margin({ bottom: 8 })

            TextInput({
              text: this.model,
              placeholder: AppConstants.DEFAULT_MODEL
            })
              .fontSize(14)
              .backgroundColor('#F5F5F5')
              .borderRadius(8)
              .padding({ left: 12, right: 12 })
              .height(44)
              .onChange((value: string) => {
                this.model = value;
              })

            Text('例如: gpt-3.5-turbo, gpt-4, deepseek-chat')
              .fontSize(11)
              .fontColor('#AAAAAA')
              .margin({ top: 4 })
          }
          .width('100%')
          .padding(16)
          .backgroundColor('#FFFFFF')
          .borderRadius(12)
          .shadow({ radius: 2, color: '#00000008', offsetY: 1 })

          // Global System Prompt Section
          this.buildSectionHeader('系统提示词')

          Column() {
            Row() {
              Text('全局系统提示词')
                .fontSize(14)
                .fontColor('#666666')
                .fontWeight(FontWeight.Medium)
            }
            .width('100%')
            .margin({ bottom: 8 })

            TextArea({
              text: this.globalSystemPrompt,
              placeholder: '设置 AI 的角色和行为，例如: 你是一个有帮助的助手...'
            })
              .fontSize(13)
              .backgroundColor('#F5F5F5')
              .borderRadius(8)
              .padding(12)
              .constraintSize({ minHeight: 100, maxHeight: 200 })
              .onChange((value: string) => {
                this.globalSystemPrompt = value;
              })

            Text('此提示词将用于所有使用全局设置的新会话')
              .fontSize(11)
              .fontColor('#AAAAAA')
              .margin({ top: 4 })
          }
          .width('100%')
          .padding(16)
          .backgroundColor('#FFFFFF')
          .borderRadius(12)
          .shadow({ radius: 2, color: '#00000008', offsetY: 1 })

          // Action Buttons
          this.buildSectionHeader('操作')

          Row({ space: 12 }) {
            // Test Connection Button
            Button() {
              Row() {
                if (this.isTesting) {
                  LoadingProgress()
                    .width(16)
                    .height(16)
                    .color('#FFFFFF')
                    .margin({ right: 6 })
                }
                Text('测试连接')
                  .fontSize(14)
                  .fontColor('#FFFFFF')
              }
            }
            .width('50%')
            .height(44)
            .backgroundColor('#42A5F5')
            .borderRadius(22)
            .borderColor(Color.Transparent)
            .onClick(() => {
              this.testConnection();
            })

            // Save Button
            Button() {
              Text(this.saveButtonText)
                .fontSize(14)
                .fontColor('#FFFFFF')
            }
            .width('50%')
            .height(44)
            .backgroundColor('#1976D2')
            .borderRadius(22)
            .borderColor(Color.Transparent)
            .onClick(() => {
              this.saveSettings();
            })
          }
          .width('100%')
          .justifyContent(FlexAlign.Center)

          // Version info
          Text('Chatbox v1.0.0')
            .fontSize(12)
            .fontColor('#CCCCCC')
            .margin({ top: 16, bottom: 24 })
            .textAlign(TextAlign.Center)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12 })
      }
      .layoutWeight(1)
      .width('100%')
      .backgroundColor('#F5F5F5')
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#FFFFFF')
  }

  @Builder
  buildSectionHeader(title: string) {
    Text(title)
      .fontSize(12)
      .fontColor('#999999')
      .fontWeight(FontWeight.Medium)
      .letterSpacing(1)
      .padding({ left: 4, top: 8 })
  }
}
