import { KeyboardAvoidMode, router, promptAction } from '@kit.ArkUI';
import { util } from '@kit.ArkTS';
import { Message } from '../model/MessageModel';
import { Session } from '../model/SessionModel';
import { ChatService, ChatConfig } from '../service/ChatService';
import { StorageService } from '../service/StorageService';
import { TokenEstimator } from '../service/TokenEstimator';
import { AppConstants } from '../constants/AppConstants';
import { MessageBubble } from '../components/MessageBubble';
import { SessionDrawer } from '../components/SessionDrawer';

@Entry
@Component
struct ChatPage {
  @State sessions: Session[] = [];
  @State currentSession: Session | null = null;
  @State messages: Message[] = [];
  @State inputText: string = '';
  @State isStreaming: boolean = false;
  @State streamingContent: string = '';
  @State streamingTimestamp: number = 0;
  @State drawerOpen: boolean = false;
  @State tokenCount: number = 0;
  @State showTokenWarning: boolean = false;
  @State editMode: boolean = false;
  @State editMessageId: string = '';
  @State dataLoaded: boolean = false;
  @State renameDialogVisible: boolean = false;
  @State renameInput: string = '';
  @State renamingSessionId: string = '';
  @State isGeneratingTitle: boolean = false;

  private chatService: ChatService = new ChatService();
  private streamingAiId: string = '';
  private scroller: Scroller = new Scroller();
  private pendingStreamingContent: string = '';
  private typingTimerId: number = -1;
  private streamShouldFinalize: boolean = false;
  private streamFinalizeIsError: boolean = false;

  async aboutToAppear(): Promise<void> {
    this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE);
    let context = getContext(this);
    await StorageService.init(context);
    await this.loadSessions();
    this.dataLoaded = true;
  }

  async loadSessions(): Promise<void> {
    let sessions = await StorageService.getAllSessions();
    if (sessions.length === 0) {
      let newSession = await this.createDefaultSession();
      sessions = [newSession];
    }
    this.sessions = sessions;
    if (!this.currentSession) {
      await this.selectSession(sessions[0]);
    }
  }

  async createDefaultSession(): Promise<Session> {
    let id = util.generateRandomUUID();
    let session = new Session(id, '新对话');
    await StorageService.insertSession(session);
    return session;
  }

  async selectSession(session: Session): Promise<void> {
    this.currentSession = session;
    let messages = await StorageService.getMessagesBySession(session.id);
    this.messages = messages;
    this.updateTokenCount();
    this.scrollToBottom();
    this.drawerOpen = false;
  }

  async createNewSession(): Promise<void> {
    let id = util.generateRandomUUID();
    let name = '对话 ' + (this.sessions.length + 1);
    let session = new Session(id, name);
    await StorageService.insertSession(session);
    this.sessions = [session, ...this.sessions];
    this.currentSession = session;
    this.messages = [];
    this.tokenCount = 0;
    this.showTokenWarning = false;
    this.drawerOpen = false;
  }

  async deleteSession(session: Session): Promise<void> {
    await StorageService.deleteSession(session.id);
    let idx = this.sessions.findIndex(s => s.id === session.id);
    if (idx >= 0) {
      this.sessions.splice(idx, 1);
    }
    if (this.currentSession && this.currentSession.id === session.id) {
      if (this.sessions.length > 0) {
        await this.selectSession(this.sessions[0]);
      } else {
        let newSession = await this.createDefaultSession();
        this.sessions = [newSession];
        this.currentSession = newSession;
        this.messages = [];
      }
    }
  }

  async handleSend(): Promise<void> {
    let text = this.inputText.trim();
    if (text.length === 0 || this.isStreaming) {
      return;
    }
    this.inputText = '';
    if (this.editMode) {
      await this.handleEditSend(text);
      return;
    }
    await this.sendUserMessage(text);
  }

  async sendUserMessage(text: string): Promise<void> {
    if (!this.currentSession) {
      return;
    }

    // Create and save user message
    let userMsgId = util.generateRandomUUID();
    let userMsg = new Message(userMsgId, this.currentSession.id, 'user', text, Date.now(), true);
    this.messages = [...this.messages, userMsg];
    await StorageService.insertMessage(userMsg);
    this.updateTokenCount();
    this.scrollToBottom();

    await this.checkContextLimit();

    // Initialize streaming state
    this.streamingAiId = util.generateRandomUUID();
    this.streamingContent = '';
    this.streamingTimestamp = Date.now();
    this.isStreaming = true;
    this.pendingStreamingContent = '';
    this.streamShouldFinalize = false;
    this.streamFinalizeIsError = false;
    this.stopTypingLoop();

    // Get settings
    let apiKey = await StorageService.getApiKey();
    if (!apiKey) {
      this.streamingContent = '请先在设置中配置 API Key';
      await this.finishStreaming(true);
      return;
    }

    let baseUrl = await StorageService.getBaseUrl();
    let model = await StorageService.getModel();

    let config: ChatConfig = {
      baseUrl: baseUrl,
      apiKey: apiKey,
      model: model
    };

    let systemPrompt = this.currentSession.useGlobalSystemPrompt ?
      await StorageService.getGlobalSystemPrompt() :
      this.currentSession.customSystemPrompt;

    let fullContent = '';
    let self = this;

    this.chatService.sendMessageStream(
      this.messages,
      systemPrompt,
      config,
      (delta: string) => {
        fullContent += delta;
        self.enqueueStreamingDelta(delta);
      },
      async () => {
        self.scheduleStreamingFinish(false);
      },
      async (error: string) => {
        let errorText = fullContent.length > 0 || self.streamingContent.length > 0 || self.pendingStreamingContent.length > 0 ?
          '\n\n[响应中断: ' + error + ']' :
          '错误: ' + error;
        self.enqueueStreamingDelta(errorText);
        self.scheduleStreamingFinish(true);
      }
    );
  }

  private async getChatConfig(): Promise<ChatConfig> {
    let baseUrl = await StorageService.getBaseUrl();
    let apiKey = await StorageService.getApiKey();
    let model = await StorageService.getModel();
    return {
      baseUrl: baseUrl,
      apiKey: apiKey,
      model: model
    };
  }

  private updateSessionInList(updatedSession: Session): void {
    let nextSession = updatedSession.clone();
    this.sessions = this.sessions.map((session: Session) => {
      return session.id === nextSession.id ? nextSession.clone() : session;
    });
    if (this.currentSession && this.currentSession.id === nextSession.id) {
      this.currentSession = nextSession;
    }
  }

  openRenameDialog(session: Session): void {
    this.renamingSessionId = session.id;
    this.renameInput = session.name;
    this.renameDialogVisible = true;
    this.drawerOpen = false;
  }

  cancelRenameDialog(): void {
    this.renameDialogVisible = false;
    this.renameInput = '';
    this.renamingSessionId = '';
  }

  async confirmRenameDialog(): Promise<void> {
    let nextName = this.renameInput.trim();
    if (nextName.length === 0) {
      promptAction.showToast({ message: '会话名称不能为空' });
      return;
    }
    let target = this.sessions.find((session: Session) => session.id === this.renamingSessionId);
    if (!target) {
      this.cancelRenameDialog();
      return;
    }
    target.name = nextName;
    target.titleGenerated = true;
    await StorageService.updateSession(target);
    let savedSession = await StorageService.getSessionById(target.id);
    this.updateSessionInList(savedSession ? savedSession : target);
    this.cancelRenameDialog();
  }

  private async maybeGenerateTitleAfterFirstReply(): Promise<void> {
    if (!this.currentSession || this.currentSession.titleGenerated || this.isGeneratingTitle) {
      return;
    }

    let finishedAssistantCount = this.messages.filter((message: Message) => {
      return message.role === 'assistant' && message.isFinished;
    }).length;
    if (finishedAssistantCount !== 1) {
      return;
    }

    await this.generateSessionTitle(this.currentSession, false);
  }

  async regenerateSessionTitle(session: Session): Promise<void> {
    this.drawerOpen = false;
    await this.generateSessionTitle(session, true);
  }

  private async generateSessionTitle(session: Session, force: boolean): Promise<void> {
    if (this.isGeneratingTitle) {
      return;
    }

    let config = await this.getChatConfig();
    if (!config.apiKey) {
      promptAction.showToast({ message: '请先在设置中配置 API Key' });
      return;
    }

    let isCurrentSession = this.currentSession !== null && session.id === this.currentSession.id;
    let messageSource = isCurrentSession ?
      this.messages :
      await StorageService.getMessagesBySession(session.id);
    if (messageSource.length === 0) {
      return;
    }

    this.isGeneratingTitle = true;
    let title = await this.chatService.generateSessionTitle(messageSource, config);
    this.isGeneratingTitle = false;

    if (title.length === 0) {
      if (force) {
        promptAction.showToast({ message: '生成标题失败' });
      }
      return;
    }

    session.name = title;
    session.titleGenerated = true;
    await StorageService.updateSession(session);
    let savedSession = await StorageService.getSessionById(session.id);
    this.updateSessionInList(savedSession ? savedSession : session);
    if (force) {
      promptAction.showToast({ message: '标题已更新' });
    }
  }

  private enqueueStreamingDelta(delta: string): void {
    if (delta.length === 0) {
      return;
    }
    this.pendingStreamingContent += delta;
    this.updateTokenCount();
    this.ensureTypingLoop();
  }

  private ensureTypingLoop(): void {
    if (this.typingTimerId !== -1) {
      return;
    }
    this.typingTimerId = setInterval(() => {
      if (this.pendingStreamingContent.length === 0) {
        this.stopTypingLoop();
        this.tryFinalizeStream();
        return;
      }

      let step = 1;
      if (this.pendingStreamingContent.length > 48) {
        step = 8;
      } else if (this.pendingStreamingContent.length > 20) {
        step = 4;
      } else if (this.pendingStreamingContent.length > 8) {
        step = 2;
      }

      this.streamingContent += this.pendingStreamingContent.slice(0, step);
      this.pendingStreamingContent = this.pendingStreamingContent.slice(step);
      this.updateTokenCount();
      this.scrollToBottom();

      if (this.pendingStreamingContent.length === 0) {
        this.tryFinalizeStream();
      }
    }, 20);
  }

  private stopTypingLoop(): void {
    if (this.typingTimerId === -1) {
      return;
    }
    clearInterval(this.typingTimerId);
    this.typingTimerId = -1;
  }

  private scheduleStreamingFinish(isError: boolean): void {
    this.streamShouldFinalize = true;
    this.streamFinalizeIsError = isError;
    this.ensureTypingLoop();
    this.tryFinalizeStream();
  }

  private tryFinalizeStream(): void {
    if (!this.streamShouldFinalize || this.pendingStreamingContent.length > 0) {
      return;
    }

    this.stopTypingLoop();
    let isError = this.streamFinalizeIsError;
    this.streamShouldFinalize = false;
    this.streamFinalizeIsError = false;
    void this.finishStreaming(isError);
  }

  async finishStreaming(isError: boolean): Promise<void> {
    if (this.currentSession) {
      let aiMsg = new Message(
        this.streamingAiId,
        this.currentSession.id,
        'assistant',
        this.streamingContent,
        this.streamingTimestamp,
        true
      );
      this.messages = [...this.messages, aiMsg];
      await StorageService.insertMessage(aiMsg);
    }
    this.isStreaming = false;
    this.pendingStreamingContent = '';
    this.stopTypingLoop();
    this.streamShouldFinalize = false;
    this.streamFinalizeIsError = false;
    this.streamingContent = '';
    this.streamingAiId = '';
    this.updateTokenCount();
    this.scrollToBottom();
    if (!isError) {
      await this.maybeGenerateTitleAfterFirstReply();
    }
  }

  cancelStream(): void {
    this.chatService.cancelRequest();
    this.stopTypingLoop();
    let bufferedContent = this.streamingContent + this.pendingStreamingContent;
    this.pendingStreamingContent = '';
    this.streamingContent = bufferedContent.length > 0 ? bufferedContent + '\n\n[已取消]' : '[已取消]';
    void this.finishStreaming(true);
  }

  async checkContextLimit(): Promise<void> {
    if (!this.currentSession) {
      return;
    }
    let systemPrompt = this.currentSession.useGlobalSystemPrompt ?
      await StorageService.getGlobalSystemPrompt() :
      this.currentSession.customSystemPrompt;
    let tokens = TokenEstimator.estimateSessionTokens(this.messages, systemPrompt);
    this.tokenCount = tokens;
    this.showTokenWarning = TokenEstimator.isOverWarning(tokens);

    if (TokenEstimator.isOverLimit(tokens)) {
      promptAction.showDialog({
        title: '上下文超限',
        message: '当前会话已超出上下文窗口限制(256K)，较早的消息将被截断。',
        buttons: [
          { text: '知道了', color: '#1976D2' }
        ]
      });
      if (this.messages.length > 20) {
        let toDelete = this.messages.slice(0, this.messages.length - 20);
        for (let msg of toDelete) {
          await StorageService.deleteMessage(msg.id);
        }
        this.messages = this.messages.slice(this.messages.length - 20);
      }
    }
  }

  updateTokenCount(): void {
    if (!this.currentSession) {
      return;
    }
    let systemPrompt = this.currentSession.useGlobalSystemPrompt ?
      '' : this.currentSession.customSystemPrompt;
    let total = TokenEstimator.estimateSessionTokens(this.messages, systemPrompt);
    if (this.isStreaming && this.streamingContent.length > 0) {
      total += TokenEstimator.estimateTokens(this.streamingContent);
    }
    this.tokenCount = total;
    this.showTokenWarning = TokenEstimator.isOverWarning(total);
  }

  // ===== Message Operations =====

  handleEdit(msg: Message): void {
    this.editMode = true;
    this.editMessageId = msg.id;
    this.inputText = msg.content;
  }

  async handleEditSend(text: string): Promise<void> {
    if (!this.currentSession) {
      return;
    }
    let targetIdx = this.messages.findIndex(m => m.id === this.editMessageId);
    if (targetIdx < 0) {
      return;
    }
    let deleteFrom = this.messages[targetIdx];
    await StorageService.deleteMessagesAfter(deleteFrom.id, this.currentSession.id);
    this.messages = this.messages.slice(0, targetIdx);

    this.editMode = false;
    this.editMessageId = '';

    await this.sendUserMessage(text);
  }

  cancelEdit(): void {
    this.editMode = false;
    this.editMessageId = '';
    this.inputText = '';
  }

  async handleFork(msg: Message): Promise<void> {
    if (!this.currentSession) {
      return;
    }
    let messagesUpTo = await StorageService.getMessagesUpTo(msg.id, this.currentSession.id);

    let newSessionId = util.generateRandomUUID();
    let newSession = new Session(newSessionId,
      'Fork - ' + this.currentSession.name, Date.now(),
      this.currentSession.customSystemPrompt,
      this.currentSession.useGlobalSystemPrompt);
    await StorageService.insertSession(newSession);

    for (let m of messagesUpTo) {
      let newMsg = new Message(
        util.generateRandomUUID(), newSessionId, m.role,
        m.content, m.timestamp + 1, true
      );
      await StorageService.insertMessage(newMsg);
    }

    this.sessions = [newSession, ...this.sessions];
    promptAction.showToast({ message: '已 Fork 到新会话' });
    await this.selectSession(newSession);
  }

  async handleDeleteOne(msg: Message): Promise<void> {
    await StorageService.deleteMessage(msg.id);
    let idx = this.messages.findIndex(m => m.id === msg.id);
    if (idx >= 0) {
      this.messages.splice(idx, 1);
      this.messages = [...this.messages];
    }
    this.updateTokenCount();
  }

  async handleDeleteFromHere(msg: Message): Promise<void> {
    if (!this.currentSession) {
      return;
    }
    await StorageService.deleteMessagesAfter(msg.id, this.currentSession.id);
    let idx = this.messages.findIndex(m => m.id === msg.id);
    if (idx >= 0) {
      this.messages = this.messages.slice(0, idx);
    }
    this.updateTokenCount();
  }

  // ===== Navigation =====

  navigateToSettings(): void {
    router.pushUrl({ url: 'pages/SettingsPage' });
  }

  scrollToBottom(): void {
    this.scroller.scrollEdge(Edge.Bottom);
  }

  toggleDrawer(): void {
    animateTo({ duration: 250, curve: Curve.EaseOut }, () => {
      this.drawerOpen = !this.drawerOpen;
    });
  }

  // ===== Build =====

  build() {
    if (!this.dataLoaded) {
      Column() {
        LoadingProgress()
          .width(36)
          .height(36)
          .color('#1976D2')
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .backgroundColor('#FFFFFF')
    } else {
      Stack() {
        Column() {
          this.buildTopBar()
          this.buildTokenBar()
          this.buildMessageList()
          this.buildInputArea()
        }
        .width('100%')
        .height('100%')
        .backgroundColor('#FFFFFF')

        SessionDrawer({
          sessions: this.sessions,
          currentSessionId: this.currentSession ? this.currentSession.id : '',
          drawerOpen: $drawerOpen,
          onSelectSession: (session: Session) => { this.selectSession(session); },
          onNewSession: () => { this.createNewSession(); },
          onDeleteSession: (session: Session) => { this.deleteSession(session); },
          onRenameSession: (session: Session) => { this.openRenameDialog(session); },
          onRegenerateTitle: (session: Session) => { this.regenerateSessionTitle(session); }
        })

        if (this.renameDialogVisible) {
          this.buildRenameDialog()
        }
      }
      .width('100%')
      .height('100%')
    }
  }

  @Builder
  buildTopBar() {
    Row() {
      Button() {
        Text('☰')
          .fontSize(22)
          .fontColor('#333333')
      }
      .width(36)
      .height(36)
      .backgroundColor(Color.Transparent)
      .onClick(() => { this.toggleDrawer(); })

      Column() {
        Text(this.currentSession ? this.currentSession.name : 'Chatbox')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor('#1A1A1A')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 8 })

      Row() {
        Text(TokenEstimator.formatTokenCount(this.tokenCount))
          .fontSize(11)
          .fontColor(this.showTokenWarning ? '#D32F2F' : '#666666')
          .fontWeight(this.showTokenWarning ? FontWeight.Bold : FontWeight.Normal)
        Text(' /256K')
          .fontSize(11)
          .fontColor('#999999')
      }
      .padding({ left: 8, right: 8, top: 4, bottom: 4 })
      .backgroundColor(this.showTokenWarning ? '#FFEBEE' : '#F5F5F5')
      .borderRadius(12)
      .margin({ right: 8 })

      Button() {
        Stack() {
          Circle()
            .width(18).height(18)
            .strokeWidth(2)
            .stroke('#666666')
            .fill(Color.Transparent)
          Circle()
            .width(5).height(5)
            .fill('#666666')
        }
      }
      .width(36)
      .height(36)
      .backgroundColor(Color.Transparent)
      .onClick(() => { this.navigateToSettings(); })
    }
    .width('100%')
    .height(52)
    .padding({ left: 8, right: 8 })
    .backgroundColor('#FAFAFA')
  }

  @Builder
  buildTokenBar() {
    if (this.tokenCount > 0) {
      Progress({
        value: this.tokenCount,
        total: AppConstants.MAX_CONTEXT_TOKENS,
        type: ProgressType.Linear
      })
        .width('100%')
        .height(3)
        .color(this.showTokenWarning ? '#D32F2F' : '#1976D2')
        .backgroundColor('#E0E0E0')
    }
  }

  @Builder
  buildMessageList() {
    if (this.messages.length === 0 && !this.isStreaming) {
      Column() {
        Column() {
          Text('AI')
            .fontSize(48)
          Text('开始新对话')
            .fontSize(18)
            .fontWeight(FontWeight.Medium)
            .fontColor('#333333')
            .margin({ top: 12, bottom: 8 })
          Text('在下方输入你的问题')
            .fontSize(14)
            .fontColor('#999999')
            .textAlign(TextAlign.Center)
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
      }
      .layoutWeight(1)
      .width('100%')
    } else {
      List({ scroller: this.scroller }) {
        ForEach(this.messages, (msg: Message) => {
          ListItem() {
            MessageBubble({
              messageId: msg.id,
              role: msg.role,
              content: msg.content,
              timestamp: msg.timestamp,
              isFinished: msg.isFinished,
              maxWidth: 340,
              onEdit: () => { this.handleEdit(msg); },
              onFork: () => { this.handleFork(msg); },
              onDelete: () => { this.handleDeleteOne(msg); },
              onDeleteFromHere: () => { this.handleDeleteFromHere(msg); }
            })
          }
          .width('100%')
        }, (msg: Message) => msg.id)

        if (this.isStreaming) {
          ListItem() {
            MessageBubble({
              messageId: 'streaming',
              role: 'assistant',
              content: this.streamingContent,
              timestamp: this.streamingTimestamp,
              isFinished: false,
              maxWidth: 340
            })
          }
          .width('100%')
        }
      }
      .layoutWeight(1)
      .width('100%')
      .backgroundColor('#FAFAFA')
    }
  }

  @Builder
  buildInputArea() {
    Column() {
      if (this.editMode) {
        Row() {
          Text('正在编辑消息')
            .fontSize(12)
            .fontColor('#1976D2')
          Blank()
          Button('取消')
            .fontSize(12)
            .fontColor('#D32F2F')
            .backgroundColor(Color.Transparent)
            .onClick(() => { this.cancelEdit(); })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 4, bottom: 4 })
        .backgroundColor('#E3F2FD')
      }

      Row() {
        TextArea({
          text: this.inputText,
          placeholder: this.editMode ? '编辑后发送...' : '输入消息...'
        })
          .fontSize(15)
          .placeholderColor('#BBBBBB')
          .constraintSize({ minHeight: 40, maxHeight: 120 })
          .layoutWeight(1)
          .backgroundColor('#F5F5F5')
          .borderRadius(20)
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
          .onChange((value: string) => {
            this.inputText = value;
          })

        if (this.isStreaming) {
          Button() {
            Text('■')
              .fontSize(18)
              .fontColor('#FFFFFF')
          }
          .width(40)
          .height(40)
          .borderRadius(20)
          .backgroundColor('#D32F2F')
          .onClick(() => { this.cancelStream(); })
          .margin({ left: 8 })
        } else {
          Button() {
            Text('↑')
              .fontSize(20)
              .fontColor('#FFFFFF')
          }
          .width(40)
          .height(40)
          .borderRadius(20)
          .backgroundColor(this.inputText.trim().length > 0 ? '#1976D2' : '#BBDEFB')
          .onClick(() => { this.handleSend(); })
          .margin({ left: 8 })
          .enabled(this.inputText.trim().length > 0)
        }
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 8, bottom: 8 })
    }
    .width('100%')
    .backgroundColor('#FFFFFF')
  }

  @Builder
  buildRenameDialog() {
    Stack() {
      Column() {
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#00000055')
      .onClick(() => {
        this.cancelRenameDialog();
      })

      Column({ space: 16 }) {
        Text('重命名会话')
          .fontSize(18)
          .fontWeight(FontWeight.Medium)
          .fontColor('#1A1A1A')
          .width('100%')
          .textAlign(TextAlign.Start)

        TextInput({
          text: this.renameInput,
          placeholder: '输入新的会话名称'
        })
          .width('100%')
          .height(44)
          .backgroundColor('#F5F5F5')
          .borderRadius(10)
          .padding({ left: 12, right: 12 })
          .onChange((value: string) => {
            this.renameInput = value;
          })

        Row({ space: 12 }) {
          Button('取消')
            .layoutWeight(1)
            .height(40)
            .fontColor('#666666')
            .backgroundColor('#EEEEEE')
            .borderRadius(20)
            .onClick(() => {
              this.cancelRenameDialog();
            })

          Button('保存')
            .layoutWeight(1)
            .height(40)
            .fontColor('#FFFFFF')
            .backgroundColor('#1976D2')
            .borderRadius(20)
            .onClick(() => {
              void this.confirmRenameDialog();
            })
        }
        .width('100%')
      }
      .width('84%')
      .padding(20)
      .backgroundColor('#FFFFFF')
      .borderRadius(18)
    }
    .width('100%')
    .height('100%')
    .zIndex(200)
  }
}
