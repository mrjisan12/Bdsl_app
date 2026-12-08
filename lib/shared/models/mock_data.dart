import 'package:flutter/material.dart';

import 'mock_models.dart';

const latestPrediction = Prediction(word: 'আমি', confidence: .947);
const speechResult = SpeechResult('পানি');
const generatedSentence = 'স্কুল';

const signWords = [
  SignWord(word: 'আমি', icon: Icons.front_hand_rounded),
  SignWord(word: 'পানি', icon: Icons.water_drop_rounded),
  SignWord(word: 'মা', icon: Icons.favorite_rounded),
];

const recentWords = ['আমি', 'পানি', 'মা', 'বাবা', 'বিশ্ববিদ্যালয়', 'স্কুল'];

const recentTranslations = [
  'পানি',
  'মা',
  'বাবা',
  'বিশ্ববিদ্যালয়',
  'কোরবানি ঈদ',
];

const conversationMessages = [
  ConversationMessage(
    text: 'আমি',
    icon: Icons.front_hand_rounded,
    isMe: false,
  ),
  ConversationMessage(
    text: 'পানি',
    icon: Icons.mic_rounded,
    isMe: true,
  ),
  ConversationMessage(
    text: 'মা',
    icon: Icons.front_hand_rounded,
    isMe: false,
  ),
];

const historyItems = [
  HistoryItem(
    icon: Icons.front_hand_rounded,
    text: 'পানি',
    time: 'সকাল ১০:২৪',
    group: 'আজ',
  ),
  HistoryItem(
    icon: Icons.mic_rounded,
    text: 'বিশ্ববিদ্যালয়',
    time: 'সকাল ৯:১২',
    group: 'আজ',
  ),
  HistoryItem(
    icon: Icons.keyboard_rounded,
    text: 'কোরবানি ঈদ',
    time: 'রাত ৮:৪০',
    group: 'গতকাল',
  ),
  HistoryItem(
    icon: Icons.front_hand_rounded,
    text: 'বাবা',
    time: 'রাত ৮:১৫',
    group: 'গতকাল',
  ),
];
