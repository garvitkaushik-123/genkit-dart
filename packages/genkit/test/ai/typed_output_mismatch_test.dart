// Copyright 2025 Google LLC
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

import 'package:genkit/genkit.dart';
import 'package:genkit/lite.dart' as lite;
import 'package:schemantic/schemantic.dart';
import 'package:test/test.dart';

/// A schema whose `parse` casts to a map, as a generated one does.
final _mapSchema = SchemanticType.from<Map<String, dynamic>>(
  jsonSchema: {'type': 'object'},
  parse: (json) => json as Map<String, dynamic>,
);

/// Replies the extractor reads as a value that is not an object.
const _replies = {
  'a number inside prose': 'Here are 3 dishes you might like.',
  'a quoted string inside prose': 'Try "Tonkotsu ramen" today.',
  'a json array': '[1, 2, 3]',
};

void main() {
  for (final MapEntry(key: label, value: reply) in _replies.entries) {
    group('output that is $label', () {
      late Genkit genkit;

      setUp(() {
        genkit = Genkit(isDevEnv: false, promptDir: null);
        genkit.defineModel(
          name: 'fake',
          fn: (request, context) async => ModelResponse(
            finishReason: .stop,
            message: Message(
              role: .model,
              content: [TextPart(text: reply)],
            ),
          ),
        );
      });

      tearDown(() async {
        await genkit.shutdown();
      });

      void expectFailedParse(GenerateResult<Map<String, dynamic>> result) {
        expect(result.output, isNull);
        expect(result.text, reply);
        expect(result.finishReason, FinishReason.stop);
        expect(result.error?.status, 'INTERNAL');
        expect(
          result.error?.message,
          startsWith('model failed to generate output matching'),
        );
        expect(result.cause, isA<TypeError>());
      }

      test('generate returns the error instead of throwing', () async {
        final result = await genkit.generate(
          model: modelRef('fake'),
          prompt: 'test',
          outputSchema: _mapSchema,
        );

        expectFailedParse(result);
      });

      test('generateStream returns the error instead of throwing', () async {
        final stream = genkit.generateStream(
          model: modelRef('fake'),
          prompt: 'test',
          outputSchema: _mapSchema,
        );
        await stream.drain<void>();

        expectFailedParse(await stream.onResult);
      });

      test('lite generate returns the error instead of throwing', () async {
        final model = await genkit.registry.lookupAction(.model, 'fake');
        final result = await lite.generate(
          model: model! as Model<dynamic>,
          prompt: 'test',
          outputSchema: _mapSchema,
        );

        expectFailedParse(result);
      });

      test('a prompt returns the error instead of throwing', () async {
        final prompt = genkit.definePrompt<dynamic, Map<String, dynamic>, void>(
          name: 'typed',
          model: modelRef('fake'),
          outputSchema: _mapSchema,
          prompt: 'test',
        );

        expectFailedParse(await prompt(null));
      });
    });
  }

  test('an output that fits the schema still parses', () async {
    final genkit = Genkit(isDevEnv: false, promptDir: null);
    addTearDown(genkit.shutdown);
    genkit.defineModel(
      name: 'fake',
      fn: (request, context) async => ModelResponse(
        finishReason: .stop,
        message: Message(
          role: .model,
          content: [TextPart(text: '{"a": 1}')],
        ),
      ),
    );

    final result = await genkit.generate(
      model: modelRef('fake'),
      prompt: 'test',
      outputSchema: _mapSchema,
    );

    expect(result.error, isNull);
    expect(result.output, {'a': 1});
  });
}
