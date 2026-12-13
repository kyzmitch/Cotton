module.exports = {
    env: {
        browser: true,
        es2022: true,
        node: true
    },
    globals: {
        webkit: 'readonly'
    },
    parserOptions: {
        ecmaVersion: 2022,
        sourceType: 'module'
    },
    overrides: [
        {
            files: ['src/**/*.js'],
            env: {
                browser: true,
                node: false
            }
        },
        {
            files: ['test/**/*.js'],
            env: {
                browser: false,
                node: true
            }
        },
        {
            files: ['js/**/*.js', 'index.html'],
            parserOptions: {
                sourceType: 'script'
            }
        }
    ],
    rules: {
    }
};