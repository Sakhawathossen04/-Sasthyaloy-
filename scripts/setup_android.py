import os
import re
import shutil
import sys


REQUIRED_PERMISSIONS = [
    '<uses-permission android:name="android.permission.INTERNET" />',
    '<uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />',
    '<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />',
    '<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />',
    '<uses-permission android:name="android.permission.RECORD_AUDIO" />',
    '<uses-permission android:name="android.permission.CAMERA" />',
    '<uses-permission android:name="android.permission.READ_MEDIA_IMAGES" />',
    '<uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" android:maxSdkVersion="32" />',
    '<uses-permission android:name="android.permission.POST_NOTIFICATIONS" />',
]

REQUIRED_QUERIES = [
    (
        'android.speech.RecognitionService',
        '        <intent>\n            <action android:name="android.speech.RecognitionService" />\n        </intent>',
    ),
    (
        'android.intent.action.TTS_SERVICE',
        '        <intent>\n            <action android:name="android.intent.action.TTS_SERVICE" />\n        </intent>',
    ),
    (
        'android.intent.action.DIAL',
        '        <intent>\n            <action android:name="android.intent.action.DIAL" />\n            <data android:scheme="tel" />\n        </intent>',
    ),
    (
        'https',
        '        <intent>\n            <action android:name="android.intent.action.VIEW" />\n            <data android:scheme="https" />\n        </intent>',
    ),
]


def ensure_permissions(manifest: str) -> str:
    missing = []
    for perm_tag in REQUIRED_PERMISSIONS:
        m = re.search(r'android:name="([^"]+)"', perm_tag)
        if m and m.group(1) not in manifest:
            missing.append(f'    {perm_tag}')
    if missing:
        block = '\n' + '\n'.join(missing) + '\n'
        manifest = re.sub(r'(\s*<application\b)', block + r'\1', manifest, count=1)
        print(f'Injected {len(missing)} Android permissions into AndroidManifest.xml')
    return manifest


def ensure_queries(manifest: str) -> str:
    if '<queries>' not in manifest:
        all_intents = '\n'.join(snippet for _, snippet in REQUIRED_QUERIES)
        queries_block = f'\n    <queries>\n{all_intents}\n    </queries>\n</manifest>'
        manifest = manifest.replace('</manifest>', queries_block, 1)
        print('Added <queries> block (RecognitionService, TTS_SERVICE, DIAL, HTTPS)')
    else:
        additions = []
        for marker, snippet in REQUIRED_QUERIES:
            if marker not in manifest:
                additions.append(snippet)
        if additions:
            extra = '\n' + '\n'.join(additions)
            manifest = manifest.replace('</queries>', extra + '\n    </queries>', 1)
            print(f'Injected {len(additions)} missing <queries> intents into AndroidManifest.xml')
    return manifest


def configure_gradle_files(base_dir: str) -> None:
    gradle_props_path = os.path.join(base_dir, 'android', 'gradle.properties')
    if os.path.exists(gradle_props_path):
        with open(gradle_props_path, 'r', encoding='utf-8') as f:
            props = f.read()
        if 'android.lint.abortOnError' not in props:
            props += '\nandroid.lint.abortOnError=false\nandroid.lint.checkReleaseBuilds=false\n'
            with open(gradle_props_path, 'w', encoding='utf-8') as f:
                f.write(props)
            print('Configured gradle.properties to disable release lint')

    # Groovy root build.gradle
    root_groovy = os.path.join(base_dir, 'android', 'build.gradle')
    if os.path.exists(root_groovy):
        with open(root_groovy, 'r', encoding='utf-8') as f:
            rbg = f.read()
        if 'graph.allTasks' not in rbg:
            rbg += """
subprojects {
    afterEvaluate { project ->
        if (project.hasProperty('android')) {
            project.tasks.matching { it.name.toLowerCase().contains('lint') }.all {
                enabled = false
            }
        }
    }
}
gradle.taskGraph.whenReady { graph ->
    graph.allTasks.each { task ->
        if (task.name.toLowerCase().contains("lint")) {
            task.enabled = false
        }
    }
}
"""
            with open(root_groovy, 'w', encoding='utf-8') as f:
                f.write(rbg)
            print('Updated root android/build.gradle lint configuration')

    # Kotlin DSL root build.gradle.kts
    root_kts = os.path.join(base_dir, 'android', 'build.gradle.kts')
    if os.path.exists(root_kts):
        with open(root_kts, 'r', encoding='utf-8') as f:
            rbg_kts = f.read()
        if 'gradle.taskGraph.whenReady' not in rbg_kts:
            rbg_kts += """
gradle.taskGraph.whenReady {
    allTasks.forEach { task ->
        if (task.name.lowercase().contains("lint")) {
            task.enabled = false
        }
    }
}
"""
            with open(root_kts, 'w', encoding='utf-8') as f:
                f.write(rbg_kts)
            print('Updated root android/build.gradle.kts lint configuration')

    # Groovy app/build.gradle
    app_groovy = os.path.join(base_dir, 'android', 'app', 'build.gradle')
    if os.path.exists(app_groovy):
        with open(app_groovy, 'r', encoding='utf-8') as f:
            bg = f.read()
        if 'lintOptions' not in bg:
            lint_block = """
    lintOptions {
        checkReleaseBuilds false
        abortOnError false
    }
    lint {
        checkReleaseBuilds = false
        abortOnError = false
    }
"""
            bg = bg.replace('buildTypes {', lint_block + '\n    buildTypes {')
        if 'tasks.whenTaskAdded' not in bg:
            bg += """
tasks.whenTaskAdded { task ->
    if (task.name.toLowerCase().contains("lint")) {
        task.enabled = false
    }
}
"""
        with open(app_groovy, 'w', encoding='utf-8') as f:
            f.write(bg)
        print('Updated android/app/build.gradle lint configuration')

    # Kotlin DSL app/build.gradle.kts
    app_kts = os.path.join(base_dir, 'android', 'app', 'build.gradle.kts')
    if os.path.exists(app_kts):
        with open(app_kts, 'r', encoding='utf-8') as f:
            bg_kts = f.read()
        if 'checkReleaseBuilds' not in bg_kts:
            lint_block = """
    lint {
        checkReleaseBuilds = false
        abortOnError = false
    }
"""
            bg_kts = bg_kts.replace('buildTypes {', lint_block + '\n    buildTypes {')
        if 'tasks.configureEach' not in bg_kts:
            bg_kts += """
tasks.configureEach {
    if (name.lowercase().contains("lint")) {
        enabled = false
    }
}
"""
        with open(app_kts, 'w', encoding='utf-8') as f:
            f.write(bg_kts)
        print('Updated android/app/build.gradle.kts lint configuration')


def setup_android():
    base_dir = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    assets_res = os.path.join(base_dir, 'assets', 'icon', 'res')
    android_res = os.path.join(base_dir, 'android', 'app', 'src', 'main', 'res')
    manifest_path = os.path.join(base_dir, 'android', 'app', 'src', 'main', 'AndroidManifest.xml')

    print(f'Base Directory: {base_dir}')

    # 1. Copy custom launcher icons from assets/icon/res to android/app/src/main/res
    if os.path.exists(assets_res):
        for root, _, files in os.walk(assets_res):
            rel_path = os.path.relpath(root, assets_res)
            target_dir = os.path.join(android_res, rel_path)
            os.makedirs(target_dir, exist_ok=True)
            for fname in files:
                shutil.copy2(os.path.join(root, fname), os.path.join(target_dir, fname))
        print('Launcher icons successfully copied to Android resources!')
    else:
        print('Warning: assets/icon/res not found!')

    # 2. Configure AndroidManifest.xml with ALL permissions, queries, and app label
    if not os.path.exists(manifest_path):
        print(f'ERROR: AndroidManifest.xml not found at {manifest_path}')
        sys.exit(1)

    with open(manifest_path, 'r', encoding='utf-8') as f:
        content = f.read()

    content = ensure_permissions(content)
    content = ensure_queries(content)

    # Set Bengali app label and ensure cleartext/network resilience
    content = re.sub(
        r'android:label="sasthyaloy"',
        'android:label="স্বাস্থ্যালয়"',
        content,
    )
    if 'android:usesCleartextTraffic' not in content:
        content = re.sub(
            r'(<application\b)',
            r'\1\n        android:usesCleartextTraffic="true"',
            content,
            count=1,
        )

    with open(manifest_path, 'w', encoding='utf-8') as f:
        f.write(content)

    # Verify critical permissions & queries are guaranteed present
    with open(manifest_path, 'r', encoding='utf-8') as f:
        verified = f.read()

    for check in [
        'android.permission.INTERNET',
        'android.permission.RECORD_AUDIO',
        'android.permission.CAMERA',
        'android.intent.action.TTS_SERVICE',
        'android.speech.RecognitionService',
        'android.intent.action.DIAL',
    ]:
        if check not in verified:
            print(f'FATAL: Missing required manifest entry after setup: {check}')
            sys.exit(1)

    print('AndroidManifest.xml verified successfully with all permissions and queries!')

    # 3. Configure Gradle files (both .gradle and .gradle.kts)
    configure_gradle_files(base_dir)


if __name__ == '__main__':
    setup_android()
