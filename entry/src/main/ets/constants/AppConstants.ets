export class AppConstants {
  static readonly DEFAULT_BASE_URL: string = 'https://api.openai.com/v1';
  static readonly DEFAULT_MODEL: string = 'gpt-3.5-turbo';
  static readonly MAX_CONTEXT_TOKENS: number = 256000;
  static readonly WARNING_TOKEN_THRESHOLD: number = 240000;
  static readonly TOKEN_CHAR_RATIO: number = 0.75;
  static readonly STORE_NAME: string = 'Chatbox.db';
  static readonly PREFERENCES_NAME: string = 'ChatboxSettings';
  static readonly DB_VERSION: number = 1;
  static readonly PAGE_SIZE: number = 20;
}
