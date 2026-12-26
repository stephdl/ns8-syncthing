<!--
  Copyright (C) 2023 Nethesis S.r.l.
  SPDX-License-Identifier: GPL-3.0-or-later
-->
<template>
  <cv-grid fullWidth>
    <cv-row>
      <cv-column class="page-title">
        <h2>{{ $t("status.title") }}</h2>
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
    <cv-row v-if="error.listBackupRepositories">
      <cv-column>
        <NsInlineNotification
          kind="error"
          :title="$t('action.list-backup-repositories')"
          :description="error.listBackupRepositories"
          :showCloseButton="false"
        />
      </cv-column>
    </cv-row>
    <cv-row v-if="error.listBackups">
      <cv-column>
        <NsInlineNotification
          kind="error"
          :title="$t('action.list-backups')"
          :description="error.listBackups"
          :showCloseButton="false"
        />
      </cv-column>
    </cv-row>
    <cv-row>
      <cv-column>
        <!-- card grid -->
        <div
          class="card-grid grid-cols-1 md:grid-cols-2 xl:grid-cols-3 3xl:grid-cols-4"
        >
          <!-- web application -->
          <NsInfoCard
            light
            :title="$t('status.syncthing_webapp')"
            :description="host ? host : $t('status.not_configured')"
            :icon="Wikis32"
            :loading="loading.getConfiguration"
            :isErrorShown="error.getConfiguration"
            :errorTitle="$t('error.cannot_retrieve_configuration')"
            :errorDescription="error.getConfiguration"
            class="min-height-card"
          >
            <template slot="content">
              <div class="card-rows">
                <div class="card-row">
                  <NsButton
                    v-if="host"
                    kind="ghost"
                    :icon="Launch20"
                    :disabled="loading.getConfiguration"
                    @click="goToWebapp"
                  >
                    {{ $t("status.open_webapp") }}
                  </NsButton>
                  <NsButton
                    v-else
                    kind="ghost"
                    :disabled="loading.getConfiguration"
                    :icon="ArrowRight20"
                    @click="goToAppPage(instanceName, 'settings')"
                  >
                    {{ $t("status.configure") }}
                  </NsButton>
                </div>
              </div>
            </template>
          </NsInfoCard>
          <!-- syncthing device -->
          <NsInfoCard
            light
            :title="$t('status.device')"
            :description="
              syncStatus.running
                ? syncStatus.version
                : $t('status.syncthing_not_running')
            "
            :icon="DataShare32"
            :loading="
              loading.getSyncStatus || loading.getConfiguration || isRestarting
            "
            :isErrorShown="error.getSyncStatus"
            :errorTitle="$t('action.get-sync-status')"
            :errorDescription="error.getSyncStatus"
            class="min-height-card"
          >
            <template slot="content">
              <div class="card-rows">
                <div v-if="syncStatus.device_id" class="card-row device-id">
                  <NsCodeSnippet
                    :copyTooltip="$t('status.copy_to_clipboard')"
                    :copy-feedback="$t('status.copied_to_clipboard')"
                    :feedback-aria-label="$t('status.copied_to_clipboard')"
                    :wrap-text="true"
                    hideExpandButton
                    >{{ syncStatus.device_id }}</NsCodeSnippet
                  >
                </div>
                <div class="card-row info-row">
                  <span class="label">{{ $t("status.sync_ports") }}</span>
                  <span>{{
                    $t("status.sync_ports_value", {
                      tcp: syncPorts.tcp || "-",
                      udp: syncPorts.udp || "-",
                    })
                  }}</span>
                </div>
                <div class="card-row info-row">
                  <span class="label">{{ $t("status.folders") }}</span>
                  <span>{{ syncStatus.folders }}</span>
                </div>
                <div class="card-row info-row">
                  <span class="label">{{
                    $t("status.connected_devices")
                  }}</span>
                  <span>{{
                    $t("status.connected_devices_value", {
                      connected: syncStatus.connected_devices,
                      total: syncStatus.devices,
                    })
                  }}</span>
                </div>
              </div>
            </template>
          </NsInfoCard>
          <!-- application -->
          <NsInfoCard
            light
            :title="status.instance || '-'"
            :description="$t('status.application')"
            :icon="Application32"
            :loading="loading.getStatus"
            class="min-height-card"
          >
            <template slot="content">
              <div class="card-rows">
                <div class="card-row">
                  <NsButton
                    kind="ghost"
                    :icon="Restart20"
                    :disabled="isRestartDisabled"
                    @click="isShownRestartModuleModal = true"
                  >
                    {{ $t("status.restart_application") }}
                  </NsButton>
                </div>
              </div>
            </template>
          </NsInfoCard>
          <!-- installation node -->
          <NsInfoCard
            light
            :title="installationNodeTitle"
            :titleTooltip="installationNodeTitleTooltip"
            :description="$t('status.installation_node')"
            :icon="Chip32"
            :loading="loading.getStatus"
            class="min-height-card"
          >
            <template slot="content">
              <div class="card-rows">
                <div class="card-row">
                  <NsButton
                    kind="ghost"
                    :icon="ArrowRight20"
                    @click="goToNodeDetails()"
                  >
                    {{ $t("status.go_to_node_details") }}
                  </NsButton>
                </div>
              </div>
            </template>
          </NsInfoCard>
          <!-- backup -->
          <NsBackupCard
            :title="core.$t('backup.title')"
            :noBackupMessage="core.$t('backup.no_backup_configured')"
            :goToBackupLabel="core.$t('backup.go_to_backup')"
            :repositoryLabel="core.$t('backup.repository')"
            :statusLabel="core.$t('common.status')"
            :statusSuccessLabel="core.$t('common.success')"
            :statusNotRunLabel="core.$t('backup.backup_has_not_run_yet')"
            :statusErrorLabel="core.$t('error.error')"
            :completedLabel="core.$t('backup.completed')"
            :durationLabel="core.$t('backup.duration')"
            :totalSizeLabel="core.$t('backup.total_size')"
            :totalFileCountLabel="core.$t('backup.total_file_count')"
            :backupDisabledLabel="core.$t('common.disabled')"
            :showMoreLabel="core.$t('common.show_more')"
            :multipleUncertainStatusLabel="
              core.$t('backup.some_backups_failed_or_are_pending')
            "
            :moduleId="instanceName"
            :moduleUiName="instanceLabel"
            :repositories="backupRepositories"
            :backups="backups"
            :loading="loading.listBackupRepositories || loading.listBackups"
            :coreContext="core"
            light
          />
          <!-- system logs -->
          <NsSystemLogsCard
            :title="core.$t('system_logs.card_title')"
            :description="
              core.$t('system_logs.card_description', {
                name: instanceLabel || instanceName,
              })
            "
            :buttonLabel="core.$t('system_logs.card_button_label')"
            :router="core.$router"
            context="module"
            :moduleId="instanceName"
            light
          />
        </div>
      </cv-column>
    </cv-row>
    <!-- services -->
    <cv-row>
      <cv-column class="page-subtitle">
        <h4>{{ $tc("status.services", 2) }}</h4>
      </cv-column>
    </cv-row>
    <cv-row v-if="servicesSection.state === 'loading'">
      <cv-column :md="4" :max="4">
        <cv-tile light>
          <cv-skeleton-text
            :paragraph="true"
            :line-count="4"
          ></cv-skeleton-text>
        </cv-tile>
      </cv-column>
    </cv-row>
    <template v-else>
      <cv-row v-if="servicesSection.state === 'not_answering'">
        <cv-column>
          <NsInlineNotification
            kind="warning"
            :title="$t('status.warning_not_answering_title')"
            :description="$t('status.warning_not_answering_description')"
            :showCloseButton="false"
          />
        </cv-column>
      </cv-row>
      <cv-row v-if="servicesSection.services.length">
        <cv-column>
          <div
            class="card-grid grid-cols-1 md:grid-cols-2 xl:grid-cols-3 3xl:grid-cols-4"
          >
            <NsSystemdServiceCard
              v-for="service in servicesSection.services"
              :key="service.name"
              light
              class="min-height-card service-state"
              :serviceName="service.name"
              :active="service.active"
              :failed="service.failed"
              :inactiveLabel="$t('status.service_inactive')"
              :failedLabel="$t('status.service_failed')"
              :icon="Cube32"
            />
          </div>
        </cv-column>
      </cv-row>
      <cv-row v-else-if="servicesSection.state !== 'not_answering'">
        <cv-column>
          <cv-tile light>
            <NsEmptyState :title="servicesTitle">
              <template v-if="servicesSection.state === 'running'" #pictogram>
                <CircleCheckPictogram />
              </template>
            </NsEmptyState>
          </cv-tile>
        </cv-column>
      </cv-row>
    </template>
    <!-- images -->
    <cv-row>
      <cv-column class="page-subtitle">
        <h4>{{ $tc("status.app_images", 2) }}</h4>
      </cv-column>
    </cv-row>
    <cv-row>
      <cv-column>
        <cv-tile light>
          <div v-if="!loading.getStatus">
            <NsEmptyState
              v-if="!status.images.length"
              :title="$t('status.no_images')"
            >
            </NsEmptyState>
            <NsDataTable
              v-else
              :allRows="status.images"
              :columns="i18nImagesTableColumns"
              :rawColumns="imagesTableColumns"
              :sortable="true"
              :pageSizes="[5, 10, 25, 50, 100]"
              :overflow-menu="false"
              isSearchable
              :searchPlaceholder="$t('status.search_images')"
              :searchClearLabel="core.$t('common.clear_search')"
              :noSearchResultsLabel="core.$t('common.no_search_results')"
              :noSearchResultsDescription="
                core.$t('common.no_search_results_description')
              "
              :itemsPerPageLabel="core.$t('pagination.items_per_page')"
              :rangeOfTotalItemsLabel="
                core.$t('pagination.range_of_total_items')
              "
              :ofTotalPagesLabel="core.$t('pagination.of_total_pages')"
              :backwardText="core.$t('pagination.previous_page')"
              :forwardText="core.$t('pagination.next_page')"
              :pageNumberLabel="core.$t('pagination.page_number')"
              @updatePage="imagesTablePage = $event"
            >
              <template slot="data">
                <cv-data-table-row
                  v-for="(row, rowIndex) in imagesTablePage"
                  :key="`${rowIndex}`"
                  :value="`${rowIndex}`"
                >
                  <cv-data-table-cell>
                    <span>
                      {{ row.name }}
                    </span>
                  </cv-data-table-cell>
                  <cv-data-table-cell>
                    <span>{{ row.size }}</span>
                  </cv-data-table-cell>
                  <cv-data-table-cell>
                    <span>{{ row.created }}</span>
                  </cv-data-table-cell>
                </cv-data-table-row>
              </template>
            </NsDataTable>
          </div>
          <cv-skeleton-text
            v-else
            :paragraph="true"
            :line-count="5"
          ></cv-skeleton-text>
        </cv-tile>
      </cv-column>
    </cv-row>
    <!-- volumes -->
    <cv-row>
      <cv-column class="page-subtitle">
        <h4>{{ $tc("status.app_volumes", 2) }}</h4>
      </cv-column>
    </cv-row>
    <cv-row>
      <cv-column>
        <cv-tile light>
          <div v-if="!loading.getStatus">
            <NsEmptyState
              v-if="!status.volumes.length"
              :title="$t('status.no_volumes')"
            >
            </NsEmptyState>
            <NsDataTable
              v-else
              :allRows="status.volumes"
              :columns="i18nVolumesTableColumns"
              :rawColumns="volumesTableColumns"
              :sortable="true"
              :pageSizes="[5, 10, 25, 50, 100]"
              :overflow-menu="false"
              isSearchable
              :searchPlaceholder="$t('status.search_volumes')"
              :searchClearLabel="core.$t('common.clear_search')"
              :noSearchResultsLabel="core.$t('common.no_search_results')"
              :noSearchResultsDescription="
                core.$t('common.no_search_results_description')
              "
              :itemsPerPageLabel="core.$t('pagination.items_per_page')"
              :rangeOfTotalItemsLabel="
                core.$t('pagination.range_of_total_items')
              "
              :ofTotalPagesLabel="core.$t('pagination.of_total_pages')"
              :backwardText="core.$t('pagination.previous_page')"
              :forwardText="core.$t('pagination.next_page')"
              :pageNumberLabel="core.$t('pagination.page_number')"
              @updatePage="volumesTablePage = $event"
            >
              <template slot="data">
                <cv-data-table-row
                  v-for="(row, rowIndex) in volumesTablePage"
                  :key="`${rowIndex}`"
                  :value="`${rowIndex}`"
                >
                  <cv-data-table-cell>
                    <span>
                      {{ row.name }}
                    </span>
                  </cv-data-table-cell>
                  <cv-data-table-cell>
                    <span>{{ row.mount }}</span>
                  </cv-data-table-cell>
                  <cv-data-table-cell>
                    <span>{{ row.created }}</span>
                  </cv-data-table-cell>
                </cv-data-table-row>
              </template>
            </NsDataTable>
          </div>
          <cv-skeleton-text
            v-else
            :paragraph="true"
            :line-count="10"
          ></cv-skeleton-text>
        </cv-tile>
      </cv-column>
    </cv-row>
    <RestartModuleModal
      :visible="isShownRestartModuleModal"
      :node="status.node"
      @hide="isShownRestartModuleModal = false"
      @restarted="refreshAfterRestart"
    />
  </cv-grid>
</template>

<script>
import to from "await-to-js";
import { mapState } from "vuex";
import {
  QueryParamService,
  TaskService,
  IconService,
  UtilService,
  PageTitleService,
} from "@nethserver/ns8-ui-lib";
import ModuleTask from "@/mixins/moduleTask";
import { servicesState } from "@/lib/services";
import RestartModuleModal from "@/components/RestartModuleModal.vue";
import Restart20 from "@carbon/icons-vue/es/restart/20";
import DataShare32 from "@carbon/icons-vue/es/data-share/32";

export default {
  name: "Status",
  components: { RestartModuleModal },
  mixins: [
    TaskService,
    QueryParamService,
    IconService,
    UtilService,
    PageTitleService,
    ModuleTask,
  ],
  pageTitle() {
    return this.$t("status.title") + " - " + this.appName;
  },
  data() {
    return {
      q: {
        page: "status",
      },
      urlCheckInterval: null,
      isRedirectChecked: false,
      redirectTimeout: 0,
      host: "",
      syncPorts: { tcp: 0, udp: 0 },
      syncStatus: {
        running: false,
        device_id: "",
        version: "",
        folders: 0,
        devices: 0,
        connected_devices: 0,
      },
      status: {
        instance: "",
        services: [],
        images: [],
        volumes: [],
      },
      backupRepositories: [],
      backups: [],
      Restart20,
      DataShare32,
      isShownRestartModuleModal: false,
      isRestarting: false,
      restartReads: 0,
      restartTimer: null,
      imagesTablePage: [],
      imagesTableColumns: ["name", "size", "created"],
      volumesTablePage: [],
      volumesTableColumns: ["name", "mount", "created"],
      loading: {
        getConfiguration: false,
        getStatus: false,
        getSyncStatus: false,
        listBackupRepositories: false,
        listBackups: false,
      },
      error: {
        getConfiguration: "",
        getStatus: "",
        getSyncStatus: "",
        listBackupRepositories: "",
        listBackups: "",
      },
    };
  },
  computed: {
    ...mapState(["instanceName", "instanceLabel", "core", "appName"]),
    installationNodeTitle() {
      if (this.status && this.status.node) {
        if (this.status.node_ui_name) {
          return this.status.node_ui_name;
        } else {
          return this.$t("status.node") + " " + this.status.node;
        }
      } else {
        return "-";
      }
    },
    installationNodeTitleTooltip() {
      if (this.status && this.status.node_ui_name) {
        return this.$t("status.node") + " " + this.status.node;
      } else {
        return "";
      }
    },
    i18nImagesTableColumns() {
      return this.i18nColumns(this.imagesTableColumns);
    },
    i18nVolumesTableColumns() {
      return this.i18nColumns(this.volumesTableColumns);
    },
    servicesSection() {
      return servicesState({
        loading: {
          ...this.loading,
          getSyncStatus: this.loading.getSyncStatus || this.isRestarting,
        },
        error: this.error,
        host: this.host,
        running: this.syncStatus.running,
        services: this.status.services || [],
      });
    },
    servicesTitle() {
      const titles = {
        not_configured: "status.not_configured",
        unknown: "status.services_unknown",
        no_services: "status.no_services",
        running: "status.all_services_running",
      };
      const key = titles[this.servicesSection.state];
      return key ? this.$t(key) : "";
    },
    isRestartDisabled() {
      const isNotConfigured = !this.error.getConfiguration && !this.host;
      return (
        this.loading.getStatus ||
        this.loading.getConfiguration ||
        !this.status.node ||
        isNotConfigured
      );
    },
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
  mounted() {
    this.redirectTimeout = setTimeout(
      () => (this.isRedirectChecked = true),
      200
    );
  },
  beforeUnmount() {
    clearTimeout(this.redirectTimeout);
  },
  beforeDestroy() {
    // also stops an answer still on its way from starting a new timer
    this.isRestarting = false;
    clearTimeout(this.restartTimer);
  },
  created() {
    this.getConfiguration();
    this.getSyncStatus();
    this.getStatus();
    this.listBackupRepositories();
  },
  methods: {
    goToWebapp() {
      window.open(`https://${this.host}`, "_blank");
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
      this.syncPorts = { tcp: config.sync_tcp_port, udp: config.sync_udp_port };
      this.loading.getConfiguration = false;
    },
    getSyncStatus() {
      this.loading.getSyncStatus = true;
      this.error.getSyncStatus = "";
      const failed = (message) => {
        this.error.getSyncStatus = message;
        this.getSyncStatusEnded();
      };
      this.runModuleTask({
        action: "get-sync-status",
        completed: (output) => {
          this.syncStatus = output;
          this.getSyncStatusEnded();
        },
        aborted: failed,
        failed,
      });
    },
    getSyncStatusEnded() {
      this.loading.getSyncStatus = false;
      if (!this.isRestarting) {
        return;
      }
      const isAnswering = !this.error.getSyncStatus && this.syncStatus.running;
      if (!isAnswering && this.restartReads < 5) {
        this.scheduleRestartRead();
        return;
      }
      this.isRestarting = false;
      this.getStatus();
    },
    refreshAfterRestart() {
      this.isRestarting = true;
      this.restartReads = 0;
      this.scheduleRestartRead();
    },
    scheduleRestartRead() {
      // systemd reports the user session ready before Syncthing has started
      clearTimeout(this.restartTimer);
      this.restartTimer = setTimeout(() => {
        this.restartReads++;
        this.getSyncStatus();
      }, 3000);
    },
    i18nColumns(cols) {
      return cols.map((col) => this.$t(`status.${col}`));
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
    async listBackupRepositories() {
      this.loading.listBackupRepositories = true;
      this.error.listBackupRepositories = "";
      const taskAction = "list-backup-repositories";
      const eventId = this.getUuid();

      // register to task error
      this.core.$root.$once(
        `${taskAction}-aborted-${eventId}`,
        this.listBackupRepositoriesAborted
      );

      // register to task completion
      this.core.$root.$once(
        `${taskAction}-completed-${eventId}`,
        this.listBackupRepositoriesCompleted
      );

      const res = await to(
        this.createClusterTaskForApp({
          action: taskAction,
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
        this.error.listBackupRepositories = this.getErrorMessage(err);
        this.loading.listBackupRepositories = false;
        return;
      }
    },
    listBackupRepositoriesAborted(taskResult, taskContext) {
      console.error(`${taskContext.action} aborted`, taskResult);
      this.error.listBackupRepositories = this.$t("error.generic_error");
      this.loading.listBackupRepositories = false;
    },
    listBackupRepositoriesCompleted(taskContext, taskResult) {
      let backupRepositories = taskResult.output.repositories.sort(
        this.sortByProperty("name")
      );
      this.backupRepositories = backupRepositories;
      this.loading.listBackupRepositories = false;
      this.listBackups();
    },
    async listBackups() {
      this.loading.listBackups = true;
      this.error.listBackups = "";
      const taskAction = "list-backups";
      const eventId = this.getUuid();

      // register to task error
      this.core.$root.$once(
        `${taskAction}-aborted-${eventId}`,
        this.listBackupsAborted
      );

      // register to task completion
      this.core.$root.$once(
        `${taskAction}-completed-${eventId}`,
        this.listBackupsCompleted
      );

      const res = await to(
        this.createClusterTaskForApp({
          action: taskAction,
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
        this.error.listBackups = this.getErrorMessage(err);
        this.loading.listBackups = false;
        return;
      }
    },
    listBackupsAborted(taskResult, taskContext) {
      console.error(`${taskContext.action} aborted`, taskResult);
      this.error.listBackups = this.$t("error.generic_error");
      this.loading.listBackups = false;
    },
    listBackupsCompleted(taskContext, taskResult) {
      let backups = taskResult.output.backups;
      backups.sort(this.sortByProperty("name"));

      // get repository name
      for (const backup of backups) {
        const repo = this.backupRepositories.find(
          (r) => r.id == backup.repository
        );

        if (repo) {
          backup.repoName = repo.name;
        }
      }
      this.backups = backups;
      this.loading.listBackups = false;
    },
    goToNodeDetails() {
      if (this.status && this.status.node) {
        this.core.$router.push(`/nodes/${this.status.node}`);
      }
    },
  },
};
</script>

<style scoped lang="scss">
@import "../styles/carbon-utils";

.device-id {
  width: 100%;
  margin-bottom: $spacing-03;
}

.info-row {
  text-align: center;
  margin-bottom: $spacing-02;
}

.label {
  font-weight: bold;
  margin-right: $spacing-03;
}

// the enabled tag would call syncthing-app "disabled" when all is well
.service-state ::v-deep .stats > :last-child {
  display: none;
}

.break-word {
  word-wrap: break-word;
  max-width: 30vw;
}
</style>
