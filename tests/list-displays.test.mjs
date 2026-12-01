import { strict as assert } from "node:assert";
import { test } from "node:test";
import { readFileSync } from "node:fs";
import ts from "typescript";

// Render the view's element tree with a controlled hook state. Native calls and
// development effects never run; these checks exercise the visible failure UI.
function render(state) {
  const source = readFileSync(
    new URL("../src/list-displays.tsx", import.meta.url),
    "utf8",
  );
  const code = ts.transpile(source, {
    module: ts.ModuleKind.CommonJS,
    jsx: ts.JsxEmit.React,
    jsxFactory: "element",
  });
  const module = { exports: {} };
  const api = {
    List: Object.assign(function List() {}, {
      EmptyView: "EmptyView",
      Item: Object.assign(function Item() {}, { Detail: "Detail" }),
    }),
    Action: Object.assign(function Action() {}, { CopyToClipboard: "Copy" }),
    ActionPanel: "ActionPanel",
    Keyboard: {
      Shortcut: { Common: { Refresh: { modifiers: ["cmd"], key: "r" } } },
    },
    Icon: {},
    environment: { isDevelopment: false },
  };
  let hook;
  const require = (name) => {
    if (name === "@raycast/api") return api;
    if (name === "@raycast/utils")
      return {
        usePromise: (...args) => {
          hook = args;
          return state;
        },
      };
    if (name === "react") return { useEffect() {} };
    if (name === "./displays") return {};
    if (name === "swift:../swift") return {};
    throw new Error(`Unexpected dependency ${name}`);
  };
  const element = (type, props, ...children) => ({
    type,
    props: props ?? {},
    children: children.flat(),
  });
  new Function("exports", "require", "module", "element", code)(
    module.exports,
    require,
    module,
    element,
  );
  return { view: module.exports.default(), hook };
}

test("a failed load persists as a failure and offers a working retry", async () => {
  let retries = 0;
  const { view, hook } = render({
    error: new Error("Helper launch failed"),
    isLoading: false,
    revalidate: async () => {
      retries++;
    },
  });
  const empty = view.children[0];
  assert.equal(empty.props.title, "Unable to Load Displays");
  assert.equal(view.props.isLoading, false);
  assert.equal(view.props.isShowingDetail, false);
  const retry = empty.props.actions.children[0];
  assert.equal(retry.props.title, "Retry");
  await retry.props.onAction();
  assert.equal(retries, 1);
  assert.equal(hook[2].failureToastOptions.title, "Unable to List Displays");
});

test("an actual empty response is distinct from failure", () => {
  const { view } = render({ data: [], isLoading: false });
  assert.equal(view.children[0].props.title, "No Displays Available");
  assert.equal(view.children[0].props.actions, undefined);
});

test("a failed refresh cannot leave stale display rows masking the error", () => {
  const { view } = render({
    data: [{ number: 1 }],
    error: new Error("Refresh failed"),
    isLoading: false,
  });
  assert.equal(view.children.length, 1);
  assert.equal(view.children[0].props.title, "Unable to Load Displays");
});

test("a successful response shows its monitor and a refresh action", () => {
  const { view } = render({
    data: [
      {
        number: 1,
        id: 1,
        uuid: "sample-id",
        name: "Sample Display",
        primary: true,
      },
    ],
    isLoading: false,
    revalidate() {},
  });
  assert.equal(view.props.isShowingDetail, true);
  assert.equal(view.children[1].props.title, "1: Sample Display");
  assert.equal(
    view.children[1].props.actions.children[2].props.title,
    "Refresh Displays",
  );
});
