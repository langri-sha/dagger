import { Project } from '@langri-sha/projen-project'

const project = new Project({
  name: 'dagger',
  package: {
    authorEmail: 'filip.dupanovic@gmail.com',
    authorName: 'Filip Dupanović',
    authorOrganization: false,
    authorUrl: 'https://langri-sha.com',
    bugsUrl: 'https://github.com/langri-sha/dagger/issues',
    copyrightYear: '2026',
    description: 'Reusable Dagger modules',
    homepage: 'https://langri-sha.com',
    license: 'MIT',
    licensed: true,
    minNodeVersion: '26.15.1',
    repository: 'langri-sha/dagger',
    type: 'module',
  },
  changesets: {
    config: { privatePackages: { version: true, tag: true } },
  },
  claude: {
    settings: {
      attribution: { commit: '', pr: '', sessionUrl: false },
    },
  },
  codeowners: {
    '*': '@langri-sha',
  },
  dagger: {
    engineVersion: 'v1.0.0',
    modules: {
      actionlint: {},
      beachball: {},
      cargo: {},
      changesets: {},
      ci: {
        dependencies: ['../typescript'],
      },
      next: {
        dependencies: ['../typescript'],
      },
      nginx: {},
      projen: {
        dependencies: ['../typescript'],
      },
      scope: {},
      supabase: {},
      terraform: {},
      typescript: {},
      vitest: {
        dependencies: ['../typescript'],
      },
      zig: {},
    },
    workspace: {
      modules: {
        ci: { source: 'ci' },
        projen: { source: 'projen' },
        changesets: { source: 'changesets' },
        actionlint: { source: 'actionlint' },
      },
    },
  },
  editorConfig: {},
  githubTemplates: {},
  lintSynthesized: {},
  pnpmWorkspace: {
    minimumReleaseAgeExclude: ['@langri-sha/*', ...Project.presetPackages],
    allowBuilds: {
      '@swc/core': false,
      esbuild: false,
      'unrs-resolver': false,
    },
  },
  prettier: {},
  readme: {
    filename: 'readme.md',
  },
  renovate: {
    extends: [
      'github>langri-sha/renovate-config',
      'customManagers:dockerfileVersions',
    ],
    packageRules: [
      {
        description:
          'Move the fixtures with their pinned projen by hand, as their snapshots are generated with it',
        matchFileNames: [
          'ci/testdata/projen/**',
          'projen/testdata/workspace/**',
        ],
        enabled: false,
      },
    ],
    customManagers: [
      {
        customType: 'regex',
        managerFilePatterns: ['/\\.(dang|sh)$/'],
        matchStrings: [
          '# renovate: datasource=(?<datasource>[\\w.-]+) depName=(?<depName>\\S+)\\s+(?:let \\w+: String! = "|export \\w+=)(?<currentValue>[^"\\s]+)',
        ],
      },
      {
        customType: 'regex',
        datasourceTemplate: 'docker',
        managerFilePatterns: ['/\\.dang$/'],
        matchStringsStrategy: 'recursive',
        matchStrings: [
          '# renovate: datasource=docker[ \\t]*\\r?\\n[ \\t]*(?:\\w+:[ \\t]*String![ \\t]*=[ \\t]*|[\\w.]*\\.from\\([ \\t]*)"[^"\\r\\n]+"[ \\t\\r\\n]*[,)]',
          '"(?<depName>[\\w./-]+(?::\\d+/[\\w./-]+)?):(?<currentValue>\\w[\\w.-]*)"',
        ],
        autoReplaceStringTemplate: '"{{{depName}}}:{{{newValue}}}"',
      },
    ],
  },
  worktrunk: {},
  skills: {
    ignore: false,
    skills: [
      {
        source: 'langri-sha/skills',
        ref: 'v1.2.0',
        skills: ['create-commit', 'create-pr'],
      },
    ],
  },
})

project.package?.addField('private', true)
project.package?.addField('packageManager', 'pnpm@12.31.0')
project.package?.addEngine('pnpm', '>= 11.0.0')

project.package?.setScript('format', 'prettier --write .')
project.package?.setScript('format:check', 'prettier --check .')

project.gitattributes.addAttributes(
  'readme',
  'text=auto',
  'linguist-language=Markdown',
)

project.synth()
