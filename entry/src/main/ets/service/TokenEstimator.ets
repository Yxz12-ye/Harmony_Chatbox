import { AppConstants } from '../constants/AppConstants';
import { Message } from '../model/MessageModel';

export class TokenEstimator {
  static estimateTokens(text: string): number {
    let count = 0;
    for (let i = 0; i < text.length; i++) {
      let char = text.charAt(i);
      let code = char.charCodeAt(0);
      if (code >= 0x4E00 && code <= 0x9FFF ||
        code >= 0x3400 && code <= 0x4DBF ||
        code >= 0xF900 && code <= 0xFAFF) {
        count += 2;
      } else if ((code >= 0x41 && code <= 0x5A) || (code >= 0x61 && code <= 0x7A)) {
        count += 0.3;
      } else {
        count += 1;
      }
    }
    return Math.ceil(count);
  }

  static estimateSessionTokens(messages: Message[], systemPrompt: string): number {
    let total = 0;
    if (systemPrompt.length > 0) {
      total += TokenEstimator.estimateTokens(systemPrompt);
    }
    for (let msg of messages) {
      total += TokenEstimator.estimateTokens(msg.content);
    }
    return total;
  }

  static formatTokenCount(tokens: number): string {
    if (tokens >= 1000) {
      return (tokens / 1000).toFixed(1) + 'K';
    }
    return tokens.toString();
  }

  static isOverWarning(tokens: number): boolean {
    return tokens >= AppConstants.WARNING_TOKEN_THRESHOLD;
  }

  static isOverLimit(tokens: number): boolean {
    return tokens >= AppConstants.MAX_CONTEXT_TOKENS;
  }
}
