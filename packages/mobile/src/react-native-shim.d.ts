declare module 'react' {
  export default any;
  export function useState<T>(initialState: T | (() => T)): [T, (v: T | ((prev: T) => T)) => void];
  export function useEffect(effect: () => void | (() => void), deps?: readonly unknown[]): void;
  export function useCallback<T extends (...args: any[]) => unknown>(callback: T, deps: readonly unknown[]): T;
  export function useMemo<T>(factory: () => T, deps: readonly unknown[]): T;
}

declare module 'react-native' {
  export const StyleSheet: any;
  export const Text: any;
  export const View: any;
  export const TextInput: any;
  export const TouchableOpacity: any;
  export const ScrollView: any;
  export const SafeAreaView: any;
  export const ActivityIndicator: any;
  export const Alert: any;
}
