// Words of a language with the endings that they can have, for an app that checks how something is spelled (the service "words" of page_services.mjs).
//
//   words.known { }          the languages that there are lists of, as ["en_US"]
//   words.read { language }  `{ rules }` and the words in `content`, at once: the two files of a Hunspell dictionary, in UTF-8

import { readOwn } from './page_fonts.mjs';
import { Reply } from './page_services.mjs';

const LANGUAGES = ['en_US'];

export class Words {
  known() { return LANGUAGES; }

  read({ language }) {
    if (!LANGUAGES.includes(language)) throw new DOMException(`The page has no words of ${language}`, 'NotFoundError');
    return new Reply({ rules: new TextDecoder().decode(readOwn(`./words/${language}.aff`)) }, { content: readOwn(`./words/${language}.dic`) });
  }
}
