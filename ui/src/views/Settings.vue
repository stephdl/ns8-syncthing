<!--
  Copyright (C) 2026 Nethesis S.r.l.
  SPDX-License-Identifier: GPL-3.0-or-later
-->
<template>
  <cv-grid fullWidth>
    <cv-row>
      <cv-column class="page-title">
        <h2>{{ $t("settings.title") }}</h2>
        <p class="page-subtitle">{{ $t("settings.one_device_description") }}</p>
      </cv-column>
    </cv-row>
    <cv-row v-if="error.getConfiguration">
      <cv-column>
        <NsInlineNotification
          kind="error"
          :title="$t('action.get-configuration')"
          :description="error.getConfiguration"
          :showCloseButton="false"
        />
      </cv-column>
    </cv-row>
    <cv-row v-if="error.getStatus">
      <cv-column>
        <NsInlineNotification
          kind="error"
          :title="$t('action.get-status')"
          :description="error.getStatus"
          :showCloseButton="false"
        />
      </cv-column>
    </cv-row>
    <cv-row>
      <cv-column>
        <cv-form
          @submit.prevent="configureModule"
          @mousedown.capture="markPointerPress"
          @focusin="keepFocusClear"
          :class="['settings-form', { 'save-failed': error.configureModule }]"
        >
          <cv-tile light class="settings-section">
            <div class="section-intro">
              <h3>{{ $t("settings.web_access") }}</h3>
              <p>{{ $t("settings.web_access_description") }}</p>
            </div>
            <div class="section-body">
              <NsInlineNotification
                v-if="isRouteMissing"
                kind="warning"
                :title="$t('settings.no_route_title')"
                :description="$t('settings.no_route_description')"
                :showCloseButton="false"
              />
              <div class="host-row mg-bottom">
                <!-- same markup as NsTextInput, so that nothing moves when the field shows -->
                <div
                  v-if="hostLockState === 'loading'"
                  class="bx--form-item host-field host-skeleton"
                  role="status"
                >
                  <div>
                    <span class="bx--label">
                      <div>{{ $t("settings.syncthing_fqdn") }}</div>
                    </span>
                  </div>
                  <div class="bx--text-input__field-wrapper">
                    <div class="bx--skeleton bx--text-input"></div>
                  </div>
                  <span class="bx--visually-hidden">{{
                    $t("common.loading")
                  }}</span>
                </div>
                <NsTextInput
                  v-else
                  :label="$t('settings.syncthing_fqdn')"
                  placeholder="sync.example.org"
                  v-model.trim="host"
                  class="host-field"
                  :invalid-message="$t(error.host)"
                  :disabled="stillLoading || hostLockState === 'locked'"
                  ref="host"
                />
                <NsButton
                  v-if="isConfigLoaded && hostLockState === 'locked'"
                  type="button"
                  kind="tertiary"
                  size="field"
                  :disabled="stillLoading"
                  @click="unlockHost"
                  >{{ $t("settings.change_host_name") }}</NsButton
                >
              </div>
              <NsInlineNotification
                v-if="hostLockState === 'unlocked'"
                kind="warning"
                :title="hostWarningTitle"
                :description="hostWarningDescription"
                :showCloseButton="false"
              />
              <NsToggle
                value="letsEncrypt"
                ref="lets_encrypt"
                :label="core.$t('apps_lets_encrypt.request_https_certificate')"
                v-model="isLetsEncryptEnabled"
                :disabled="stillLoading"
                class="mg-bottom"
              >
                <template #tooltip>
                  <div class="mg-bottom-sm">
                    {{ core.$t("apps_lets_encrypt.lets_encrypt_tips") }}
                  </div>
                  <div class="mg-bottom-sm">
                    <cv-link @click="goToCertificates">
                      {{ core.$t("apps_lets_encrypt.go_to_tls_certificates") }}
                    </cv-link>
                  </div>
                </template>
                <template slot="text-left">{{
                  $t("settings.disabled")
                }}</template>
                <template slot="text-right">{{
                  $t("settings.enabled")
                }}</template>
              </NsToggle>
              <NsInlineNotification
                v-if="isLetsEncryptCurrentlyEnabled && !isLetsEncryptEnabled"
                kind="warning"
                :title="
                  core.$t('apps_lets_encrypt.lets_encrypt_disabled_warning')
                "
                :description="
                  core.$t(
                    'apps_lets_encrypt.lets_encrypt_disabled_warning_description',
                    {
                      node: status.node_ui_name
                        ? status.node_ui_name
                        : status.node,
                    }
                  )
                "
                :showCloseButton="false"
              />
              <div v-if="certificate" ref="certificate_error">
                <NsInlineNotification
                  kind="error"
                  :title="
                    core.$t('apps_lets_encrypt.cannot_obtain_certificate')
                  "
                  :showCloseButton="false"
                >
                  <template #description>
                    <div class="flex flex-col gap-2">
                      <div
                        v-for="(detail, index) in certificate.details"
                        :key="index"
                      >
                        {{ detail }}
                      </div>
                    </div>
                  </template>
                </NsInlineNotification>
              </div>
            </div>
          </cv-tile>
          <cv-tile light class="settings-section">
            <div class="section-intro">
              <h3>{{ $t("settings.authentication") }}</h3>
              <p>{{ $t("settings.authentication_description") }}</p>
            </div>
            <div class="section-body">
              <cv-radio-group vertical class="mg-bottom maxwidth">
                <cv-radio-button
                  :label="$t('settings.auth_mode_local')"
                  value="local"
                  v-model="authMode"
                  :disabled="stillLoading"
                  ref="auth_mode"
                />
                <cv-radio-button
                  :label="$t('settings.auth_mode_ldap')"
                  value="ldap"
                  v-model="authMode"
                  :disabled="stillLoading"
                />
              </cv-radio-group>
              <template v-if="authMode === 'local'">
                <p class="tile-help">
                  {{
                    isAdminPasswordSet
                      ? $t("settings.admin_account_info_set")
                      : $t("settings.admin_account_info_first")
                  }}
                </p>
                <NsToggle
                  v-if="isAdminPasswordSet"
                  key="changeAdminPassword"
                  value="changeAdminPassword"
                  :label="$t('settings.change_admin_password')"
                  v-model="isChangePassword"
                  :disabled="stillLoading"
                  class="mg-bottom"
                >
                  <template slot="text-left">{{
                    $t("settings.disabled")
                  }}</template>
                  <template slot="text-right">{{
                    $t("settings.enabled")
                  }}</template>
                </NsToggle>
                <NsPasswordInput
                  v-if="isPasswordActive"
                  key="adminPassword"
                  v-model="adminPassword"
                  :newPasswordLabel="$t('settings.admin_password')"
                  :confirmPasswordLabel="$t('settings.admin_password_confirm')"
                  :newPasswordInvalidMessage="$t(error.admin_password)"
                  :confirmPasswordInvalidMessage="
                    $t(error.admin_password_confirm)
                  "
                  :passwordHideLabel="core.$t('password.hide_password')"
                  :passwordShowLabel="core.$t('password.show_password')"
                  :lengthLabel="core.$t('password.long_enough')"
                  :lowercaseLabel="core.$t('password.lowercase_letter')"
                  :uppercaseLabel="core.$t('password.uppercase_letter')"
                  :numberLabel="core.$t('password.number')"
                  :symbolLabel="core.$t('password.symbol')"
                  :equalLabel="core.$t('password.equal')"
                  :focus="focusPasswordField"
                  :minLength="8"
                  :disabled="stillLoading"
                  @passwordValidation="onAdminPasswordValidation"
                  class="mg-bottom maxwidth"
                />
              </template>
              <template v-else>
                <NsInlineNotification
                  v-if="isConfigLoaded && !userDomainOptions.length"
                  kind="warning"
                  :title="$t('settings.no_user_domain_title')"
                  :description="$t('settings.no_user_domain_description')"
                  :actionLabel="$t('settings.go_to_domains')"
                  @action="goToDomains"
                  :showCloseButton="false"
                />
                <template v-else>
                  <p class="tile-help">
                    {{ $t("settings.ldap_info_description") }}
                  </p>
                  <NsComboBox
                    v-model="userDomain"
                    :title="$t('settings.user_domain')"
                    :label="$t('settings.choose_user_domain')"
                    :options="userDomainOptions"
                    :autoFilter="true"
                    :autoHighlight="true"
                    :invalid-message="$t(error.user_domain)"
                    :disabled="stillLoading"
                    class="mg-bottom maxwidth"
                    ref="user_domain"
                  />
                  <NsComboBox
                    :key="allowedGroupComboKey"
                    v-model="allowedGroup"
                    :title="$t('settings.allowed_group')"
                    :label="
                      loading.listDomainGroups
                        ? $t('common.loading')
                        : $t('settings.choose_allowed_group')
                    "
                    :options="allowedGroupOptions"
                    :autoFilter="true"
                    :autoHighlight="true"
                    :invalid-message="$t(error.allowed_group)"
                    :disabled="
                      stillLoading || loading.listDomainGroups || !userDomain
                    "
                    class="mg-bottom maxwidth"
                    ref="allowed_group"
                  />
                  <NsInlineNotification
                    v-if="error.listDomainGroups"
                    kind="error"
                    :title="$t('action.list-domain-groups')"
                    :description="error.listDomainGroups"
                    :showCloseButton="false"
                  />
                </template>
              </template>
              <NsInlineNotification
                v-if="isSessionNoticeShown"
                kind="info"
                :title="$t('settings.sessions_title')"
                :description="$t('settings.sessions_description')"
                :showCloseButton="false"
              />
            </div>
          </cv-tile>
          <cv-tile light class="settings-section">
            <div class="section-intro">
              <h3>{{ $t("settings.network") }}</h3>
              <p>{{ $t("settings.network_help") }}</p>
            </div>
            <div class="section-body">
              <div v-if="syncPorts.tcp" class="ports mg-bottom">
                <span class="ports-label">{{
                  $t("settings.sync_ports_title")
                }}</span>
                <span class="ports-value">{{
                  $t("status.sync_ports_value", {
                    tcp: syncPorts.tcp,
                    udp: syncPorts.udp,
                  })
                }}</span>
                <p class="tile-help">{{ $t("status.sync_ports_help") }}</p>
              </div>
              <NsToggle
                value="globalDiscovery"
                :label="$t('settings.global_discovery')"
                v-model="isGlobalDiscoveryEnabled"
                :disabled="stillLoading"
                class="mg-bottom"
              >
                <template #tooltip>
                  {{ $t("settings.global_discovery_tooltip") }}
                </template>
                <template slot="text-left">{{
                  $t("settings.disabled")
                }}</template>
                <template slot="text-right">{{
                  $t("settings.enabled")
                }}</template>
              </NsToggle>
              <NsToggle
                value="relays"
                :label="$t('settings.relays')"
                v-model="isRelaysEnabled"
                :disabled="stillLoading"
                class="mg-bottom"
              >
                <template #tooltip>
                  {{ $t("settings.relays_tooltip") }}
                </template>
                <template slot="text-left">{{
                  $t("settings.disabled")
                }}</template>
                <template slot="text-right">{{
                  $t("settings.enabled")
                }}</template>
              </NsToggle>
              <NsInlineNotification
                v-if="directAddress"
                kind="info"
                :title="$t('settings.direct_only_title')"
                :description="
                  $t('settings.direct_only_description', {
                    address: directAddress,
                  })
                "
                :showCloseButton="false"
              />
            </div>
          </cv-tile>
          <cv-tile light class="settings-section">
            <div class="section-intro">
              <h3>{{ $t("settings.files_and_backup") }}</h3>
              <p>{{ $t("settings.folders_path_description") }}</p>
            </div>
            <div class="section-body">
              <NsToggle
                value="backupData"
                :label="$t('settings.backup_data')"
                v-model="isBackupDataEnabled"
                :disabled="stillLoading"
                class="mg-bottom"
              >
                <template #tooltip>
                  {{ $t("settings.backup_data_tooltip") }}
                </template>
                <template slot="text-left">{{
                  $t("settings.disabled")
                }}</template>
                <template slot="text-right">{{
                  $t("settings.enabled")
                }}</template>
              </NsToggle>
              <NsInlineNotification
                v-if="isConfigLoaded && !isBackupDataEnabled"
                kind="warning"
                :title="$t('settings.backup_data_off_title')"
                :description="$t('settings.backup_data_off_description')"
                :showCloseButton="false"
              />
            </div>
          </cv-tile>
          <!-- sticky stops at its parent: keep the bar a direct child of the form -->
          <div ref="saveBar" class="save-bar">
            <NsInlineNotification
              v-if="error.configureModule"
              kind="error"
              :title="$t('action.configure-module')"
              :description="error.configureModule"
              :showCloseButton="false"
              class="save-error"
            />
            <NsButton
              kind="primary"
              :icon="Save20"
              :loading="loading.configureModule"
              :disabled="isSaveDisabled"
              >{{ $t("settings.save") }}</NsButton
            >
          </div>
        </cv-form>
      </cv-column>
    </cv-row>
  </cv-grid>
</template>

<script>
import to from "await-to-js";
import { mapState } from "vuex";
import {
  QueryParamService,
  UtilService,
  TaskService,
  IconService,
  PageTitleService,
} from "@nethserver/ns8-ui-lib";
import ModuleTask from "@/mixins/moduleTask";
import { loginChanged, sortErrors } from "@/lib/settingsForm";
import { hostState, knownDevices } from "@/lib/hostLock";

// above the longest normal answer of get-sync-status, about 72 s
const SYNC_STATUS_TIMEOUT_MS = 90000;

export default {
  name: "Settings",
  mixins: [
    TaskService,
    IconService,
    UtilService,
    QueryParamService,
    PageTitleService,
    ModuleTask,
  ],
  pageTitle() {
    return this.$t("settings.title") + " - " + this.appName;
  },
  data() {
    return {
      q: {
        page: "settings",
      },
      status: {},
      certificate: null,
      // the last loaded configuration
      saved: null,
      isConfigLoaded: false,
      isLoginSaved: false,
      pointerPress: false,
      urlCheckInterval: null,
      host: "",
      configuredHost: "",
      // the get-sync-status answer, null while unknown
      syncStatus: null,
      // to drop the answer of an older call
      syncStatusCall: 0,
      isHostUnlocked: false,
      isLetsEncryptEnabled: false,
      isLetsEncryptCurrentlyEnabled: false,
      isRouteConfigured: true,
      authMode: "local",
      adminPassword: "",
      isAdminPasswordSet: false,
      isChangePassword: false,
      adminPasswordValidation: null,
      focusPasswordField: { element: "" },
      // empty until the configuration loads: NsComboBox shows the label only when the value changes
      userDomain: "",
      userDomains: [],
      allowedGroup: "",
      domainGroups: [],
      allowedGroupComboKey: 0,
      isGlobalDiscoveryEnabled: true,
      isRelaysEnabled: true,
      isBackupDataEnabled: true,
      syncPorts: { tcp: 0, udp: 0 },
      loading: {
        getConfiguration: false,
        configureModule: false,
        getSyncStatus: false,
        getStatus: false,
        listDomainGroups: false,
      },
      error: {
        getConfiguration: "",
        configureModule: "",
        getStatus: "",
        listDomainGroups: "",
        host: "",
        lets_encrypt: "",
        auth_mode: "",
        admin_password: "",
        admin_password_confirm: "",
        user_domain: "",
        allowed_group: "",
        global_discovery: "",
        relays: "",
        backup_data: "",
      },
    };
  },
  computed: {
    ...mapState(["instanceName", "core", "appName"]),
    stillLoading() {
      return this.loading.getConfiguration || this.loading.configureModule;
    },
    hostLockState() {
      return hostState(
        this.configuredHost,
        this.syncStatus,
        this.isHostUnlocked,
        this.loading.getConfiguration,
        this.loading.getSyncStatus
      );
    },
    knownDeviceCount() {
      return knownDevices(this.syncStatus);
    },
    hostWarningTitle() {
      const count = this.knownDeviceCount;
      if (count === null) {
        return this.$t("settings.devices_may_know_server_title");
      }
      return this.$tc("settings.devices_know_server_title", count, { count });
    },
    hostWarningDescription() {
      // an unknown count takes the plural
      const count = this.knownDeviceCount === null ? 2 : this.knownDeviceCount;
      return this.$tc("settings.devices_know_server_description", count);
    },
    isSaveDisabled() {
      return (
        this.stillLoading ||
        // a save without the configuration would write default values
        !this.isConfigLoaded ||
        (this.authMode === "ldap" && !this.userDomains.length)
      );
    },
    isLoginChanged() {
      return loginChanged(this.saved, {
        auth_mode: this.authMode,
        admin_password: this.adminPassword,
        user_domain: this.userDomain,
        allowed_group: this.allowedGroup,
      });
    },
    isSessionNoticeShown() {
      return this.isConfigLoaded && (this.isLoginChanged || this.isLoginSaved);
    },
    directAddress() {
      if (
        !this.isConfigLoaded ||
        this.isGlobalDiscoveryEnabled ||
        this.isRelaysEnabled ||
        !this.host ||
        !this.syncPorts.tcp
      ) {
        return "";
      }
      return `tcp://${this.host}:${this.syncPorts.tcp}`;
    },
    isPasswordActive() {
      // before the configuration loads every instance looks unconfigured
      if (!this.isConfigLoaded) {
        return false;
      }
      return !this.isAdminPasswordSet || this.isChangePassword;
    },
    isRouteMissing() {
      // a first configuration has no route yet: only a saved host without route needs the warning
      return (
        this.isConfigLoaded && this.configuredHost && !this.isRouteConfigured
      );
    },
    userDomainOptions() {
      return this.userDomains.map((domain) => ({
        name: domain,
        label: domain,
        value: domain,
      }));
    },
    allowedGroupOptions() {
      // keep the saved group selectable even if the list cannot be loaded
      const groups = new Set(this.domainGroups);
      if (this.allowedGroup) {
        groups.add(this.allowedGroup);
      }
      return [...groups].sort().map((group) => ({
        name: group,
        label: group,
        value: group,
      }));
    },
  },
  watch: {
    adminPassword() {
      this.error.admin_password = "";
      this.error.admin_password_confirm = "";
    },
    isChangePassword() {
      this.resetPassword();
    },
    authMode() {
      this.resetPassword();
    },
    userDomain(newDomain, oldDomain) {
      if (newDomain === oldDomain) {
        return;
      }
      if (newDomain) {
        this.error.user_domain = "";
      }
      if (oldDomain) {
        this.allowedGroup = "";
      }
      this.listDomainGroups();
    },
  },
  created() {
    this.getConfiguration();
    this.getStatus();
  },
  beforeDestroy() {
    this.dropSyncStatusCall();
  },
  beforeRouteEnter(to, from, next) {
    next((vm) => {
      vm.watchQueryData(vm);
      vm.urlCheckInterval = vm.initUrlBindingForApp(vm, vm.q.page);
    });
  },
  beforeRouteLeave(to, from, next) {
    clearInterval(this.urlCheckInterval);
    next();
  },
  methods: {
    goToCertificates() {
      this.core.$router.push("/settings/tls-certificates");
    },
    goToDomains() {
      this.core.$router.push("/domains");
    },
    resetPassword() {
      this.adminPassword = "";
      this.adminPasswordValidation = null;
      this.error.admin_password = "";
      this.error.admin_password_confirm = "";
    },
    // The focus of a press comes in the same task as its mouse down. A touch tap sends the mouse down after the release
    markPointerPress(event) {
      // a tap on Save must not stop the scroll to the field with an error
      if (this.$refs.saveBar.contains(event.target)) {
        return;
      }
      this.pointerPress = true;
      setTimeout(() => {
        this.pointerPress = false;
      }, 0);
    },
    // The browser takes a field under the bar as visible and does not scroll to it.
    // A press must not scroll: the page would move before the release and the click would be lost
    keepFocusClear(event) {
      const field = event.target;
      const bar = this.$refs.saveBar;
      if (this.pointerPress || !bar || bar.contains(field)) {
        return;
      }
      // the error text under the field needs about 4rem
      const bottom = field.getBoundingClientRect().bottom + 64;
      if (bottom <= bar.getBoundingClientRect().top) {
        return;
      }
      // Unlike the focus itself, this honours scroll-margin-bottom
      field.scrollIntoView({ block: "nearest" });
      // A field taller than the free space keeps its top in view
      if (field.getBoundingClientRect().top < 0) {
        field.scrollIntoView({ block: "start" });
      }
    },
    focusField(name) {
      if (name === "admin_password" || name === "admin_password_confirm") {
        // always a new object, so that the same field gets the focus again
        this.focusPasswordField = {
          element:
            name === "admin_password" ? "newPassword" : "confirmPassword",
        };
        return;
      }
      this.$nextTick(() => {
        const field = this.$refs[name];
        if (!field) {
          return;
        }
        field.focus();
        // the focus opens the list of a combo box, which covers the error text
        if (typeof field.doOpen === "function") {
          field.doOpen(false);
        }
        const notification = this.$refs.certificate_error;
        if (name === "lets_encrypt" && notification) {
          notification.scrollIntoView({ block: "nearest" });
          // a long error keeps its title in view
          if (notification.getBoundingClientRect().top < 0) {
            notification.scrollIntoView({ block: "start" });
          }
        }
      });
    },
    onAdminPasswordValidation(validation) {
      this.adminPasswordValidation = validation;
    },
    getStatus() {
      this.loading.getStatus = true;
      this.error.getStatus = "";
      const failed = (message) => {
        this.error.getStatus = message;
        this.loading.getStatus = false;
      };
      this.runModuleTask({
        action: "get-status",
        completed: (output) => {
          this.status = output;
          this.loading.getStatus = false;
        },
        aborted: failed,
        failed,
      });
    },
    getConfiguration() {
      this.loading.getConfiguration = true;
      this.error.getConfiguration = "";
      const failed = (message) => {
        this.error.getConfiguration = message;
        this.loading.getConfiguration = false;
      };
      this.runModuleTask({
        action: "get-configuration",
        completed: this.getConfigurationCompleted,
        aborted: failed,
        failed,
      });
    },
    getConfigurationCompleted(config) {
      this.host = config.host;
      this.configuredHost = config.host;
      this.isLetsEncryptEnabled = config.lets_encrypt;
      this.isLetsEncryptCurrentlyEnabled = config.lets_encrypt;
      this.isRouteConfigured = config.route_configured;
      this.isAdminPasswordSet = config.admin_password_set;
      this.userDomains = config.user_domains_list;
      this.authMode = config.auth_mode;
      // a deleted domain stays empty: the admin picks another one or goes back to local login
      const hasDomain = config.user_domains_list.includes(config.user_domain);
      // the group must be set before the domain watcher fires, and only for an existing domain
      this.allowedGroup = hasDomain ? config.allowed_group : "";
      this.userDomain = hasDomain ? config.user_domain : "";
      this.isGlobalDiscoveryEnabled = config.global_discovery;
      this.isRelaysEnabled = config.relays;
      this.isBackupDataEnabled = config.backup_data;
      this.syncPorts = { tcp: config.sync_tcp_port, udp: config.sync_udp_port };
      this.isChangePassword = false;
      this.resetPassword();
      if (config.auth_mode === "ldap" && config.user_domain && !hasDomain) {
        this.error.user_domain = "settings.user_domain_not_found";
      }

      this.saved = config;
      this.isConfigLoaded = true;
      this.loading.getConfiguration = false;
      if (config.host) {
        this.getSyncStatus();
      } else {
        this.focusField("host");
      }
    },
    // No error banner: a failed call leaves the host locked, which is the safe answer
    getSyncStatus() {
      const call = ++this.syncStatusCall;
      this.loading.getSyncStatus = true;
      const failed = () => this.endSyncStatusCall(call, null);
      // the core can lose the event of a task: the skeleton must still end
      this.syncStatusTimer = setTimeout(failed, SYNC_STATUS_TIMEOUT_MS);
      this.runModuleTask({
        action: "get-sync-status",
        completed: (output) => this.endSyncStatusCall(call, output),
        aborted: failed,
        failed,
      });
    },
    endSyncStatusCall(call, output) {
      if (call !== this.syncStatusCall) {
        return;
      }
      this.syncStatus = output;
      this.dropSyncStatusCall();
    },
    // a later answer of the current call changes nothing
    dropSyncStatusCall() {
      clearTimeout(this.syncStatusTimer);
      this.syncStatusCall++;
      this.loading.getSyncStatus = false;
    },
    unlockHost() {
      this.isHostUnlocked = true;
      // the button leaves the page and would take the focus with it
      this.focusField("host");
    },
    async listDomainGroups() {
      this.domainGroups = [];
      this.error.listDomainGroups = "";
      if (!this.userDomain) {
        return;
      }
      this.loading.listDomainGroups = true;
      const taskAction = "list-domain-groups";
      const eventId = this.getUuid();
      this.core.$root.$once(
        `${taskAction}-aborted-${eventId}`,
        this.listDomainGroupsAborted
      );
      this.core.$root.$once(
        `${taskAction}-completed-${eventId}`,
        this.listDomainGroupsCompleted
      );
      const res = await to(
        this.createClusterTaskForApp({
          action: taskAction,
          data: { domain: this.userDomain },
          extra: {
            title: this.$t("action." + taskAction),
            isNotificationHidden: true,
            eventId,
          },
        })
      );
      const err = res[0];
      if (err) {
        console.error(`error creating task ${taskAction}`, err);
        this.error.listDomainGroups = this.getErrorMessage(err);
        this.loading.listDomainGroups = false;
        return;
      }
    },
    listDomainGroupsAborted(taskResult, taskContext) {
      console.error(`${taskContext.action} aborted`, taskResult);
      this.error.listDomainGroups = this.$t("error.generic_error");
      this.loading.listDomainGroups = false;
    },
    listDomainGroupsCompleted(taskContext, taskResult) {
      // ignore a late answer for a domain that is no longer selected
      if (taskContext.data.domain !== this.userDomain) {
        return;
      }
      this.domainGroups = taskResult.output.groups.map((g) => g.group);
      // NsComboBox does not refresh its selection when options change
      this.allowedGroupComboKey++;
      this.loading.listDomainGroups = false;
    },
    validateConfigureModule() {
      this.clearErrors(this);
      this.certificate = null;
      let isValidationOk = true;

      // called in page order: the first error gets the focus
      const fail = (field, message) => {
        this.error[field] = message;
        if (isValidationOk) {
          this.focusField(field);
        }
        isValidationOk = false;
      };

      if (!this.host) {
        fail("host", "common.required");
      }
      if (this.authMode === "local" && this.isPasswordActive) {
        const v = this.adminPasswordValidation;
        const isStrong =
          v &&
          v.isLengthOk &&
          v.isLowercaseOk &&
          v.isUppercaseOk &&
          v.isNumberOk &&
          v.isSymbolOk;
        if (!isStrong) {
          fail("admin_password", "settings.admin_password_too_weak");
        } else if (new TextEncoder().encode(this.adminPassword).length > 72) {
          // Syncthing hashes with bcrypt, which refuses longer passwords
          fail("admin_password", "settings.admin_password_too_long");
        } else if (!v.isEqualOk) {
          fail("admin_password_confirm", "settings.admin_password_mismatch");
        }
      }
      if (this.authMode === "ldap") {
        if (!this.userDomain) {
          fail("user_domain", "common.required");
        }
        if (!this.allowedGroup) {
          fail("allowed_group", "common.required");
        }
      }
      return isValidationOk;
    },
    configureModuleValidationFailed(validationErrors) {
      this.loading.configureModule = false;
      const { fields, certificate, first, other } =
        sortErrors(validationErrors);
      for (const { name, message } of fields) {
        this.error[name] = message;
      }
      this.certificate = certificate;
      if (other) {
        this.error.configureModule = this.$t("error.validation_error");
      }
      // a disabled field cannot take the focus or be corrected
      if (this.error.host) {
        this.isHostUnlocked = true;
      }
      if (first) {
        this.focusField(first);
      }
    },
    configureModule() {
      if (!this.validateConfigureModule()) {
        return;
      }

      this.loading.configureModule = true;

      // read now: the reload after the save makes the form match again
      const isLoginChanged = this.isLoginChanged;
      const ldap = this.authMode === "ldap";
      const data = {
        host: this.host,
        lets_encrypt: this.isLetsEncryptEnabled,
        auth_mode: this.authMode,
        user_domain: ldap ? this.userDomain : "",
        allowed_group: ldap ? this.allowedGroup : "",
        global_discovery: this.isGlobalDiscoveryEnabled,
        relays: this.isRelaysEnabled,
        backup_data: this.isBackupDataEnabled,
      };
      if (!ldap && this.isPasswordActive) {
        data.admin_password = this.adminPassword;
      }

      const failed = (message) => {
        this.error.configureModule = message;
        this.loading.configureModule = false;
      };
      this.runModuleTask({
        action: "configure-module",
        data,
        title: this.$t("settings.instance_configuration", {
          instance: this.instanceName,
        }),
        description: this.$t("settings.configuring"),
        isNotificationHidden: false,
        completed: () => this.configureModuleCompleted(isLoginChanged),
        aborted: failed,
        validationFailed: this.configureModuleValidationFailed,
        failed,
      });
    },
    configureModuleCompleted(isLoginChanged) {
      this.loading.configureModule = false;
      if (isLoginChanged) {
        this.isLoginSaved = true;
      }
      // the lock comes back with the new host
      this.isHostUnlocked = false;
      this.syncStatus = null;
      this.dropSyncStatusCall();
      this.getConfiguration();
    },
  },
};
</script>

<style scoped lang="scss">
@import "../styles/carbon-utils";
.mg-bottom {
  margin-bottom: $spacing-06;
}

.mg-bottom-md {
  margin-bottom: $spacing-05;
}

.mg-top {
  margin-top: $spacing-07;
}

.maxwidth {
  max-width: 38rem;
}

// The button goes under the field when the row is too narrow
.host-row {
  display: flex;
  flex-wrap: wrap;
  align-items: flex-end;
  gap: $spacing-05;
}

.host-field {
  flex: 1 1 14rem;
}

// The row has the margin: the one of the library would push the button below the field
.host-row .host-field.bx--form-item {
  margin-bottom: 0;
}

.page-subtitle {
  margin-top: $spacing-03;
  max-width: 48rem;
  color: $text-02;
}

.settings-section {
  display: flex;
  gap: $spacing-05 $spacing-07;
  margin-bottom: $spacing-07;
  padding: $spacing-07;
}

.section-intro {
  // Same width in every tile: a long title wraps instead of widening the column
  flex: 0 0 clamp(150px, 28%, 240px);
  overflow-wrap: break-word;
  hyphens: auto;

  h3 {
    margin-bottom: $spacing-03;
  }

  p {
    color: $text-02;
  }
}

.section-body {
  flex: 1 1 0;
  min-width: 0;
  max-width: 40rem;
}

.save-bar {
  position: sticky;
  bottom: 0;
  z-index: 1;
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: flex-end;
  gap: $spacing-05;
  padding: $spacing-05 $spacing-07;
  background-color: $ui-02;
  border-top: 1px solid $ui-03;
}

.save-bar .save-error {
  flex: 1 1 20rem;
  max-width: none;
  // The notification style has a bottom margin of its own
  margin: 0;
}

// Carbon gives a notification 18rem at least: too wide for a phone
.settings-form ::v-deep .bx--inline-notification {
  min-width: 0;
}

// Without it the browser sees a field under the bar as visible and does not scroll
.settings-form ::v-deep * {
  scroll-margin-bottom: 10rem;
}

// The bar is higher on a phone while the error shows
.settings-form.save-failed ::v-deep * {
  scroll-margin-bottom: 17rem;
}

.settings-form .save-bar ::v-deep * {
  scroll-margin-bottom: 0;
}

@media (max-width: 41.98rem) {
  .settings-section {
    flex-direction: column;
  }

  .section-intro {
    flex: none;
  }

  .settings-section,
  .save-bar {
    padding: $spacing-05;
  }
}

.tile-help {
  margin-bottom: $spacing-06;
  max-width: 38rem;
  color: $text-02;
}

.ports {
  max-width: 38rem;
}

.ports-label {
  font-weight: 600;
  margin-right: $spacing-03;
}
</style>
