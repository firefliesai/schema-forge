import { existsSync } from 'node:fs';
import { loadEnvFile } from 'node:process';

import ts from 'typescript';
import { configDefaults, defineConfig } from 'vitest/config';

const liveSpecs = ['src/llm-tool.spec.ts', 'src/llm-schema-v3.spec.ts'];

const { options } = ts.getParsedCommandLineOfConfigFile(
  'tsconfig.json',
  {},
  {
    ...ts.sys,
    onUnRecoverableConfigFileDiagnostic: (diagnostic) => {
      throw new Error(ts.flattenDiagnosticMessageText(diagnostic.messageText, '\n'));
    },
  },
)!;

export default defineConfig(({ mode }) => {
  const live = mode === 'live';
  if (live && existsSync('.env')) loadEnvFile('.env');

  return {
    plugins: [
      {
        name: 'typescript-decorator-metadata',
        enforce: 'pre',
        transform(source, id) {
          if (!id.endsWith('.ts') || id.includes('/node_modules/')) return;

          // Match the compiler used for publication: Vite's metadata inference is partial.
          const { outputText, sourceMapText } = ts.transpileModule(source, {
            fileName: id,
            compilerOptions: {
              ...options,
              module: ts.ModuleKind.ESNext,
              sourceMap: true,
              declaration: false,
            },
          });

          return { code: outputText, map: sourceMapText };
        },
      },
    ],
    test: {
      include: live ? liveSpecs : ['src/**/*.spec.ts'],
      exclude: live ? configDefaults.exclude : [...configDefaults.exclude, ...liveSpecs],
      fileParallelism: !live,
    },
  };
});
