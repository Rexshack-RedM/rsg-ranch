-- Copyright (C) 2026 RexShackGaming
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Free software under the GNU GPL v3 or later, WITHOUT ANY WARRANTY. See LICENSE.

fx_version 'cerulean'
rdr3_warning 'I acknowledge that this is a prerelease build of RedM, and I am aware my resources *will* become incompatible once RedM ships.'
game 'rdr3'

description 'rsg-ranch'
version '3.8.0'
license 'GPL-3.0-or-later'

shared_scripts {
    '@rsg-core/shared/locale.lua',
    'shared/config.lua',
}

client_scripts {
    'client/menu.lua',
    'client/client.lua',
    'client/npcs.lua',
    'client/modules/*.lua',
    'client/exports.lua'
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/database.lua',
    'server/server.lua',
    'server/modules/orders.lua',
    'server/modules/admin.lua',
    'server/versionchecker.lua',
    'server/exports.lua'
}

dependencies {
    'rsg-core',
    'rsg-inventory',
    'rsg-target',
    'rsg-wellpump',
    'rsg-gizmo',
    'rsg-society',
    'oxmysql',
}

ui_page 'html/index.html'

files {
    'locales/*.json',
    'html/index.html',
    'html/style.css',
    'html/app.js',
    'html/admin.js',
}

lua54 'yes'

escrow_ignore {
    'html/*',
    'installation/*',
    'locales/*',
    'shared/*',
    'README.md'
}
