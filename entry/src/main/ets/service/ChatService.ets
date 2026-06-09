import { http } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';
import { Message } from '../model/MessageModel';

export interface ChatConfig {
  baseUrl: string;
  apiKey: string;
  model: string;
}

interface ApiMessage {
  role: string;
  content: string;
}

interface ChoiceDelta {
  content?: string;
}

interface ChoiceItem {
  delta: ChoiceDelta;
  finish_reason: string;
}

interface StreamChunk {
  choices: ChoiceItem[];
}

interface ResponseMessage {
  content?: string;
}

interface ResponseChoiceItem {
  message?: ResponseMessage;
}

interface ChatCompletionResponse {
  choices?: ResponseChoiceItem[];
}

interface ErrorResponse {
  error: ErrorDetail;
}

interface ErrorDetail {
  message: string;
}

interface TitleResult {
  title: string;
}

class StreamCompletionState {
  value: boolean = false;
}

export class ChatService {
  private httpRequest: http.HttpRequest | null = null;
  private isCancelled: boolean = false;

  private parseSsePayload(
    text: string,
    onChunk: (delta: string) => void,
    onComplete: () => void,
    streamCompletedRef: StreamCompletionState
  ): boolean {
    let emitted = false;
    let lines = text.split('\n');
    for (let line of lines) {
      line = line.trim();
      if (line.length === 0 || !line.startsWith('data: ')) {
        continue;
      }
      let data = line.substring(6);
      if (data === '[DONE]') {
        if (!streamCompletedRef.value) {
          streamCompletedRef.value = true;
          onComplete();
        }
        emitted = true;
        continue;
      }
      try {
        let json: StreamChunk = JSON.parse(data) as StreamChunk;
        let choices: ChoiceItem[] = json.choices;
        if (!choices || choices.length === 0) {
          continue;
        }
        let choice: ChoiceItem = choices[0];
        if (choice.delta && choice.delta.content) {
          onChunk(choice.delta.content);
          emitted = true;
        }
        if (choice.finish_reason && choice.finish_reason.length > 0) {
          if (!streamCompletedRef.value) {
            streamCompletedRef.value = true;
            onComplete();
          }
          emitted = true;
        }
      } catch (err) {
        // Ignore malformed SSE lines and continue parsing.
      }
    }
    return emitted;
  }

  private parseJsonPayload(text: string, onChunk: (delta: string) => void): boolean {
    try {
      let json: ChatCompletionResponse = JSON.parse(text) as ChatCompletionResponse;
      let content = json.choices?.[0]?.message?.content;
      if (content && content.length > 0) {
        onChunk(content);
        return true;
      }
    } catch (err) {
      // Not a JSON chat completion payload.
    }
    return false;
  }

  cancelRequest(): void {
    this.isCancelled = true;
    if (this.httpRequest) {
      try {
        this.httpRequest.destroy();
      } catch (e) {
        // ignore
      }
      this.httpRequest = null;
    }
  }

  async generateSessionTitle(
    messages: Message[],
    config: ChatConfig
  ): Promise<string> {
    let sourceTexts: string[] = [];
    for (let msg of messages) {
      if (!msg.isFinished || msg.content.trim().length === 0) {
        continue;
      }
      let prefix = msg.role === 'user' ? '用户' : '助手';
      sourceTexts.push(prefix + ': ' + msg.content.trim());
      if (sourceTexts.length >= 4) {
        break;
      }
    }

    let prompt = '请根据下面的对话内容总结一个简短中文会话标题。要求：' +
      '1. 只输出标题文本；2. 不要加引号、句号、编号；3. 长度控制在8到16个汉字；' +
      '4. 标题要准确概括用户主要问题。\n\n' + sourceTexts.join('\n');

    let titleMessages: ApiMessage[] = [
      { role: 'system', content: '你是一个会话标题生成器。' },
      { role: 'user', content: prompt }
    ];

    let body = JSON.stringify({
      model: config.model,
      messages: titleMessages,
      stream: false
    });

    let url = config.baseUrl;
    if (!url.endsWith('/')) {
      url += '/';
    }
    url += 'chat/completions';

    let httpReq = http.createHttp();
    try {
      let response = await httpReq.request(url, {
        method: http.RequestMethod.POST,
        header: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ' + config.apiKey
        },
        extraData: body,
        expectDataType: http.HttpDataType.STRING,
        usingProtocol: http.HttpProtocol.HTTP1_1,
        connectTimeout: 15000,
        readTimeout: 30000
      });

      if (response.responseCode !== 200) {
        return '';
      }

      let responseText = typeof response.result === 'string' ? response.result as string : '';
      if (responseText.length === 0) {
        return '';
      }

      let json: ChatCompletionResponse = JSON.parse(responseText) as ChatCompletionResponse;
      let title = json.choices?.[0]?.message?.content ?? '';
      title = title.replace(/[\r\n]/g, '').trim();
      title = title.replace(/^["'“”‘’]+|["'“”‘’]+$/g, '').trim();
      if (title.length > 24) {
        title = title.slice(0, 24);
      }
      return title;
    } catch (err) {
      return '';
    } finally {
      httpReq.destroy();
    }
  }

  sendMessageStream(
    messages: Message[],
    systemPrompt: string,
    config: ChatConfig,
    onChunk: (delta: string) => void,
    onComplete: () => void,
    onError: (error: string) => void
  ): void {
    this.isCancelled = false;

    let apiMessages: ApiMessage[] = [];
    if (systemPrompt.length > 0) {
      apiMessages.push({ role: 'system', content: systemPrompt });
    }
    for (let msg of messages) {
      if (msg.isFinished) {
        apiMessages.push({ role: msg.role, content: msg.content });
      }
    }

    let body = JSON.stringify({
      model: config.model,
      messages: apiMessages,
      stream: true
    });

    let url = config.baseUrl;
    if (!url.endsWith('/')) {
      url += '/';
    }
    url += 'chat/completions';

    let httpReq = http.createHttp();
    this.httpRequest = httpReq;
    let streamCompleted = false;
    let receivedPayload = false;
    let streamCompletedRef = new StreamCompletionState();

    httpReq.on('dataReceive', (chunk: ArrayBuffer) => {
      if (this.isCancelled) {
        return;
      }
      try {
        let decoder = new util.TextDecoder();
        let text = decoder.decodeToString(new Uint8Array(chunk));
        let parsed = this.parseSsePayload(text, onChunk, onComplete, streamCompletedRef);
        if (parsed) {
          receivedPayload = true;
        }
        streamCompleted = streamCompletedRef.value;
      } catch (e) {
        // data receive errors are non-fatal
      }
    });

    httpReq.on('dataEnd', () => {
      if (!streamCompleted && !this.isCancelled && receivedPayload) {
        streamCompleted = true;
        onComplete();
      }
    });

    httpReq.request(url, {
      method: http.RequestMethod.POST,
      header: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer ' + config.apiKey
      },
      extraData: body,
      expectDataType: http.HttpDataType.STRING,
      usingProtocol: http.HttpProtocol.HTTP1_1,
      connectTimeout: 30000,
      readTimeout: 120000
    }).then((response: http.HttpResponse) => {
      if (this.isCancelled) {
        return;
      }
      if (response.responseCode === 200 && !streamCompleted) {
        let responseText = typeof response.result === 'string' ? response.result as string : '';
        let parsed = false;
        if (responseText.length > 0 && !receivedPayload) {
          parsed = this.parseSsePayload(responseText, onChunk, onComplete, streamCompletedRef);
          streamCompleted = streamCompletedRef.value;
          if (!streamCompleted) {
            parsed = this.parseJsonPayload(responseText, onChunk) || parsed;
          }
        }
        if (!streamCompleted) {
          streamCompleted = true;
          if (parsed) {
            onComplete();
          } else {
            onError('模型未返回可解析内容，请检查 Base URL、模型名或服务端流式协议');
          }
        }
      } else if (response.responseCode === 401) {
        if (!streamCompleted) {
          streamCompleted = true;
          onError('API Key 无效，请检查设置');
        }
      } else if (response.responseCode === 429) {
        if (!streamCompleted) {
          streamCompleted = true;
          onError('请求频率过高，请稍后重试');
        }
      } else if (response.responseCode !== 200) {
        if (!streamCompleted) {
          streamCompleted = true;
          let errMsg = '请求失败 (' + response.responseCode + ')';
          try {
            let respStr: string = response.result as string;
            let errJson: ErrorResponse = JSON.parse(respStr) as ErrorResponse;
            if (errJson.error && errJson.error.message) {
              errMsg = errJson.error.message;
            }
          } catch (e) {
            // use default
          }
          onError(errMsg);
        }
      }
    }).catch((err: Object) => {
      if (!this.isCancelled && !streamCompleted) {
        streamCompleted = true;
        let msg = '网络请求失败';
        if (err && typeof err === 'object') {
          let errObj = err as Record<string, Object>;
          if (errObj.message) {
            msg = errObj.message as string;
          }
        }
        onError(msg);
      }
    }).finally(() => {
      this.httpRequest = null;
    });
  }
}
